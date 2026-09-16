import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { CloudDeviceSnapshots } from '../../model/cloudsync/CloudDeviceSnapshot';
import { CloudDeviceStore, CloudDeviceDocumentLike } from '../../model/cloudsync/CloudSyncCoordinator';

/**
 * 云目录里的多设备文件。读枚举全部设备的文件（新设备/重装靠这个把数据拿回来），
 * 写只写本机那一份——每个文件只有一个写者，不会触发端云协同的整文件写冲突。
 */
export class CloudDeviceFileStore implements CloudDeviceStore {
  diagnosticStage: string = 'cloud_directory';
  private context: common.UIAbilityContext;
  private static readonly MAX_BYTES: number = 2 * 1024 * 1024;
  /** 设备多到这个数说明出了问题（比如反复重装刷出孤儿文件），不再盲目全读 */
  private static readonly MAX_DEVICE_FILES: number = 32;

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  /** 读出所有设备的快照文件。单个文件坏掉只跳过它，不让一份坏文件毁掉整次恢复。 */
  async readAll(): Promise<CloudDeviceDocumentLike[]> {
    const root = await this.resolveRoot();
    this.diagnosticStage = 'dir_list';
    const names = await fileIo.listFile(root);
    const documents: CloudDeviceDocumentLike[] = [];
    let seen = 0;
    for (const name of names) {
      const deviceTag = CloudDeviceSnapshots.deviceTagFromFileName(name);
      if (deviceTag === undefined) {
        continue;
      }
      seen++;
      if (seen > CloudDeviceFileStore.MAX_DEVICE_FILES) {
        break;
      }
      try {
        documents.push({ deviceTag: deviceTag, document: await this.readOne(`${root}/${name}`) });
      } catch (_) {
        // 这一份读不出来（还没缓存下来、被截断、编码坏了）：跳过，其余设备照常合并
      }
    }
    return documents;
  }

  /** 读本机那一份。文件不存在返回 undefined —— 新设备的正常状态，不是错误。 */
  async readOwn(deviceTag: string): Promise<string | undefined> {
    const root = await this.resolveRoot();
    const path = `${root}/${CloudDeviceSnapshots.fileName(deviceTag)}`;
    try {
      return await this.readOne(path);
    } catch (error) {
      if ((error as BusinessError).code === 13900002) {
        return undefined;
      }
      throw error as Error;
    }
  }

  async writeOwn(deviceTag: string, document: string): Promise<void> {
    const root = await this.resolveRoot();
    const path = `${root}/${CloudDeviceSnapshots.fileName(deviceTag)}`;
    this.diagnosticStage = 'file_encode';
    const bytes = new util.TextEncoder('utf-8').encodeInto(document);
    if (bytes.length === 0 || bytes.length > CloudDeviceFileStore.MAX_BYTES) {
      throw new Error('INVALID_CLOUD_FILE_SIZE_OR_TYPE');
    }
    this.diagnosticStage = 'file_open';
    const file = await fileIo.open(path,
      fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.NOFOLLOW);
    try {
      this.diagnosticStage = 'file_write';
      let total = 0;
      while (total < bytes.length) {
        const size = Math.min(65536, bytes.length - total);
        const chunk = new ArrayBuffer(size);
        new Uint8Array(chunk).set(bytes.subarray(total, total + size));
        const written = await fileIo.write(file.fd, chunk);
        if (written <= 0) {
          throw new Error('CLOUD_FILE_WRITE_INCOMPLETE');
        }
        total += written;
      }
      this.diagnosticStage = 'file_flush';
      await fileIo.fsync(file.fd);
      const after = await fileIo.stat(file.fd);
      if (!after.isFile() || after.size !== bytes.length) {
        throw new Error('CLOUD_FILE_WRITE_INCOMPLETE');
      }
    } finally {
      await fileIo.close(file);
    }
  }

  /** 只删本机那一份。别的设备的文件一律不碰——那台设备可能只是还没开机。 */
  async removeOwn(deviceTag: string): Promise<boolean> {
    const root = await this.resolveRoot();
    const path = `${root}/${CloudDeviceSnapshots.fileName(deviceTag)}`;
    this.diagnosticStage = 'file_delete';
    try {
      await fileIo.unlink(path);
      return true;
    } catch (error) {
      if ((error as BusinessError).code === 13900002) {
        return false;
      }
      throw error as Error;
    }
  }

  async ownFilePath(deviceTag: string): Promise<string> {
    const root = await this.resolveRoot();
    return `${root}/${CloudDeviceSnapshots.fileName(deviceTag)}`;
  }

  private async readOne(path: string): Promise<string> {
    this.diagnosticStage = 'file_open';
    const file = await fileIo.open(path, fileIo.OpenMode.READ_ONLY | fileIo.OpenMode.NOFOLLOW);
    try {
      this.diagnosticStage = 'file_stat';
      const before = await fileIo.stat(file.fd);
      if (!before.isFile() || before.size <= 0 || before.size > CloudDeviceFileStore.MAX_BYTES) {
        throw new Error('INVALID_CLOUD_FILE_SIZE_OR_TYPE');
      }
      this.diagnosticStage = 'file_read';
      // 多读一个字节可以发现读取途中文件变长，而不至于把半截内容当完整的
      const bytes = new Uint8Array(before.size + 1);
      let total = 0;
      while (total < bytes.length) {
        const chunk = new ArrayBuffer(Math.min(65536, bytes.length - total));
        const count = await fileIo.read(file.fd, chunk);
        if (count === 0) {
          break;
        }
        bytes.set(new Uint8Array(chunk, 0, count), total);
        total += count;
      }
      const after = await fileIo.stat(file.fd);
      if (total !== before.size || after.size !== before.size || after.mtime !== before.mtime) {
        throw new Error('CLOUD_FILE_CHANGED_OR_INCOMPLETE');
      }
      this.diagnosticStage = 'file_decode';
      const decoder = util.TextDecoder.create('utf-8', { fatal: true, ignoreBOM: true });
      return decoder.decodeToString(bytes.subarray(0, total), { stream: false });
    } finally {
      await fileIo.close(file);
    }
  }

  private async resolveRoot(): Promise<string> {
    this.diagnosticStage = 'cloud_directory';
    const root = this.context.cloudFileDir;
    if (typeof root !== 'string' || !root.startsWith('/') || root.length < 2) {
      throw new Error('CLOUD_DIRECTORY_UNAVAILABLE');
    }
    this.diagnosticStage = 'cloud_directory_stat';
    const directory = await fileIo.stat(root);
    if (!directory.isDirectory()) {
      throw new Error('CLOUD_DIRECTORY_UNAVAILABLE');
    }
    return root;
  }
}
