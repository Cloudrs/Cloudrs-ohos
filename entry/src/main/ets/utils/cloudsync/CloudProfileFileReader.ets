import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { CloudSnapshotReader } from '../../model/cloudsync/CloudRestoreProbe';

/** Read one fixed app-private diagnostic file; no mkdir, creation, writing or deletion. */
export class CloudProfileFileReader implements CloudSnapshotReader {
  diagnosticStage: string = 'cloud_directory';
  private context: common.UIAbilityContext;
  private static readonly MAX_BYTES: number = 2 * 1024 * 1024;
  private static readonly FILE_NAME: string = 'cloudrs-account-profiles-v1.json';

  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }

  async read(): Promise<string> {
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
    const path = `${root}/${CloudProfileFileReader.FILE_NAME}`;
    this.diagnosticStage = 'file_open';
    const file = await fileIo.open(path, fileIo.OpenMode.READ_ONLY | fileIo.OpenMode.NOFOLLOW);
    try {
      this.diagnosticStage = 'file_stat';
      const before = await fileIo.stat(file.fd);
      if (!before.isFile() || before.size <= 0 || before.size > CloudProfileFileReader.MAX_BYTES) {
        throw new Error('INVALID_CLOUD_FILE_SIZE_OR_TYPE');
      }
      // One extra byte catches growth without reading an unbounded input.
      this.diagnosticStage = 'file_read';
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
}
