import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import { CloudSnapshotWriter } from '../../model/cloudsync/CloudRestoreProbe';

/**
 * DEBUG 联调专用：只写/删 cloudFileDir 根目录下那一个固定诊断文件。
 * 不建目录、不递归、不接受外部路径，也不碰云目录里的其他任何文件。
 */
export class CloudProfileFileWriter implements CloudSnapshotWriter {
  diagnosticStage: string = 'cloud_directory';
  private context: common.UIAbilityContext;
  private static readonly MAX_BYTES: number = 2 * 1024 * 1024;
  private static readonly FILE_NAME: string = 'cloudrs-account-profiles-v1.json';

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  async write(document: string): Promise<void> {
    const path = await this.resolvePath();
    this.diagnosticStage = 'file_encode';
    const encoder = new util.TextEncoder('utf-8');
    const bytes = encoder.encodeInto(document);
    if (bytes.length === 0 || bytes.length > CloudProfileFileWriter.MAX_BYTES) {
      throw new Error('INVALID_CLOUD_FILE_SIZE_OR_TYPE');
    }
    // TRUNC 就地覆写：整个流程只产出这一个文件，不留 .tmp 之类的残骸在用户云空间里。
    // 写一半失败留下的是读路径能识别的损坏文件，重跑一次即可修好。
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
      this.diagnosticStage = 'file_verify';
      const after = await fileIo.stat(file.fd);
      if (!after.isFile() || after.size !== bytes.length) {
        throw new Error('CLOUD_FILE_WRITE_INCOMPLETE');
      }
    } finally {
      await fileIo.close(file);
    }
  }

  async remove(): Promise<boolean> {
    const path = await this.resolvePath();
    this.diagnosticStage = 'file_delete';
    try {
      // unlink 摘的是链接本身，不会跟随符号链接删到别处
      await fileIo.unlink(path);
      return true;
    } catch (error) {
      if ((error as BusinessError).code === 13900002) {
        return false;
      }
      throw error as Error;
    }
  }

  /** 诊断用：拿到那个固定文件的绝对路径，供查询它的上云状态 */
  async path(): Promise<string> {
    return this.resolvePath();
  }

  private async resolvePath(): Promise<string> {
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
    return `${root}/${CloudProfileFileWriter.FILE_NAME}`;
  }
}
