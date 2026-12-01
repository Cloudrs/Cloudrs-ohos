import Constant from '../model/Constant';
import { CloudApi } from '../model/net/CloudApi';
import { HttpCallback, UploadRequestResponse } from '../model/net/ApiTypes';
import { ObjectUpload } from '../model/net/ObjectParam';
import PhotoBackupSessionStore, { PhotoBackupSessionData } from '../model/PhotoBackupSessionStore';
import { FileSystemUtil } from './FileSystemUtil';
import { ApiErrorUtil } from './ApiErrorUtil';
import UploadConflictResolver from './UploadConflictResolver';
import AppLogger from './AppLogger';
import { http } from '@kit.NetworkKit';
import fs from '@ohos.file.fs';

const TAG: string = 'PhotoBackupUploader';

export enum PhotoBackupUploadResult {
  COMPLETED = 'completed',
  EXISTS = 'exists',
  PAUSED = 'paused',
  CANCELED = 'canceled'
}

/**
 * Cloudreve 创建上传会话时返回"对象已存在"（overwrite=false 撞到云端同名文件）。
 * 把冲突单独返回给上层，由相册备份策略选择新的 "(n)" 文件名重试。
 * 不能直接当成功：同名文件可能并不是同一张照片。
 */
function isObjectExistedError(err: Error): boolean {
  return ApiErrorUtil.isObjectExisted(err?.message ?? '');
}

export interface PhotoBackupUploadCallbacks {
  onSessionCreated?: (session: PhotoBackupSessionData) => void
  onProgress?: (uploadedBytes: number) => void
  isPauseRequested?: () => boolean
  isCancelRequested?: () => boolean
}

export class PhotoBackupUploadInterrupted extends Error {
  reason: PhotoBackupUploadResult;

  constructor(reason: PhotoBackupUploadResult) {
    super(reason);
    this.reason = reason;
  }
}

/**
 * 相册备份的分块上传器：把 Cloudreve upload session 的生命周期落到 ETS 层。
 *
 * 与文件 Tab 的 UploadManager 走同一底层 chunk API（uploadLocalFileChunk*），
 * 但不共享 TransferDatabase / TransportObject / LazyDataSource — 避免把相册备份
 * 塞进文件 Tab 的传输列表。sessionId 存到独立的 PhotoBackupSessionStore，
 * 让「暂停 / 关闭备份 / App 被杀 / 网络断」都能显式 deleteUploadSession，
 * 从根上避免 Cloudreve 侧 orphan session 占位导致父目录/文件删不掉。
 *
 * 存储策略支持：local / remote 走 native chunk API；oss 走 uploadOssChunks
 * （预签名分片直传 + completeUrl 完成回调）；其余云存储（s3/cos/obs/ks3/qiniu）
 * 仍不支持，显式报错。
 */
class PhotoBackupUploaderImpl {
  async uploadOne(
    itemId: string,
    cachePath: string,
    remotePath: string,
    fileName: string,
    total: number,
    lastModifiedMs: number,
    callbacks?: PhotoBackupUploadCallbacks
  ): Promise<PhotoBackupUploadResult> {
    let session: PhotoBackupSessionData;
    try {
      session = await this.openSession(itemId, cachePath, remotePath, fileName, total, lastModifiedMs, callbacks);
    } catch (err) {
      if (err instanceof PhotoBackupUploadInterrupted) {
        return err.reason;
      }
      if (err instanceof Error && isObjectExistedError(err)) {
        AppLogger.info(TAG, `remote already has ${fileName}, request renamed retry`);
        PhotoBackupSessionStore.remove(itemId);
        return PhotoBackupUploadResult.EXISTS;
      }
      throw err instanceof Error ? err : new Error(String(err));
    }

    try {
      await this.uploadByChunks(itemId, cachePath, session, total, callbacks);
      PhotoBackupSessionStore.remove(itemId);
      return PhotoBackupUploadResult.COMPLETED;
    } catch (err) {
      if (err instanceof PhotoBackupUploadInterrupted) {
        if (err.reason === PhotoBackupUploadResult.CANCELED) {
          await this.deleteSession(remotePath, session.sessionId);
          PhotoBackupSessionStore.remove(itemId);
        }
        return err.reason;
      }
      // 真失败（网络 / 服务端）：主动 delete session 防 orphan，错误详情必须落日志——
      // 失败项只会在传输列表里显示一句摘要，没有这行日志就无从取证
      const message = err instanceof Error ? err.message : String(err);
      AppLogger.error(TAG, `upload failed ${fileName} (session=${session.sessionId}): ${message}`);
      await this.deleteSession(remotePath, session.sessionId);
      PhotoBackupSessionStore.remove(itemId);
      throw err instanceof Error ? err : new Error(String(err));
    }
  }

  /** 主动清理某个 item 的 session（用于外部检测到孤儿 / 关闭备份时批量清理） */
  async cleanupSession(data: PhotoBackupSessionData): Promise<void> {
    await this.deleteSession(data.remotePath, data.sessionId);
    if (data.cachePath.length > 0) {
      await FileSystemUtil.unlinkIfExists(data.cachePath);
    }
    PhotoBackupSessionStore.remove(data.itemId);
  }

  /** 清所有已知 session（关闭备份 / 用户切换等场景） */
  async cleanupAll(): Promise<void> {
    const all = PhotoBackupSessionStore.list();
    for (const data of all) {
      await this.deleteSession(data.remotePath, data.sessionId);
      if (data.cachePath.length > 0) {
        await FileSystemUtil.unlinkIfExists(data.cachePath);
      }
    }
    PhotoBackupSessionStore.clear();
  }

  /**
   * 建会话（或续用本地存档的会话）；撞上 40054「上传会话已存在」时先清掉服务端
   * 残留的占位再试一次。
   *
   * 这条自愈路径是必需的：备份失败时 uploader 会删服务端会话再抹掉本地存档，
   * 而删除在 V3 上一直是空操作（native 侧误以为 V3 没有删除接口），于是每失败
   * 一次就在服务端留一个永久占位，本地却连 sessionId 都没了。之后这张照片每次
   * 备份都撞同一个 40054，要等服务端 GC（upload_session_timeout 默认 24h）。
   * 反馈里"47 张照片反复无法上传"就是这么来的。
   */
  private async openSession(
    itemId: string,
    cachePath: string,
    remotePath: string,
    fileName: string,
    total: number,
    lastModifiedMs: number,
    callbacks?: PhotoBackupUploadCallbacks
  ): Promise<PhotoBackupSessionData> {
    this.throwIfInterrupted(callbacks);
    try {
      return await this.resolveSession(itemId, cachePath, remotePath, fileName, total, lastModifiedMs, callbacks);
    } catch (err) {
      if (err instanceof PhotoBackupUploadInterrupted) {
        throw err;
      }
      const message = err instanceof Error ? err.message : String(err);
      if (!ApiErrorUtil.isUploadSessionExisted(message)) {
        throw err instanceof Error ? err : new Error(message);
      }
      const knownSessionId = PhotoBackupSessionStore.get(itemId)?.sessionId ?? '';
      AppLogger.warn(TAG, `create session hit 40054 for ${fileName}, clearing stale placeholder`);
      const cleared = await UploadConflictResolver.clear(remotePath, knownSessionId, true);
      if (!cleared) {
        // 没清掉任何东西就重试只会再撞一次同样的错，直接把原错误抛出去
        throw err instanceof Error ? err : new Error(message);
      }
      PhotoBackupSessionStore.remove(itemId);
      this.throwIfInterrupted(callbacks);
      return await this.resolveSession(itemId, cachePath, remotePath, fileName, total, lastModifiedMs, callbacks);
    }
  }

  private async resolveSession(
    itemId: string,
    cachePath: string,
    remotePath: string,
    fileName: string,
    total: number,
    lastModifiedMs: number,
    callbacks?: PhotoBackupUploadCallbacks
  ): Promise<PhotoBackupSessionData> {
    const existing = PhotoBackupSessionStore.get(itemId);
    const now = new Date().getTime();
    if (existing && !PhotoBackupSessionStore.isExpired(existing, now)
        && existing.remotePath === remotePath && existing.total === total
        && existing.sessionId.length > 0) {
      if (existing.cachePath !== cachePath) {
        if (existing.cachePath.length > 0) {
          await FileSystemUtil.unlinkIfExists(existing.cachePath);
        }
        existing.cachePath = cachePath;
        existing.updatedAt = now;
        PhotoBackupSessionStore.put(existing);
      }
      AppLogger.info(TAG, `resume session ${existing.sessionId} offset=${existing.offset} chunk=${existing.chunkIndex}`);
      return existing;
    }
    if (existing) {
      // 旧 session 不能续用（过期 / 路径变了 / cache 丢了）：先把服务端占位删掉
      await this.deleteSession(existing.remotePath, existing.sessionId);
      PhotoBackupSessionStore.remove(itemId);
    }
    this.throwIfInterrupted(callbacks);
    const created = await this.createSession(remotePath, fileName, total, lastModifiedMs);
    const data: PhotoBackupSessionData = {
      itemId,
      remotePath,
      cachePath,
      sessionId: created.sessionId,
      chunkSize: created.chunkSize,
      uploadUrls: created.uploadUrls ?? [],
      credential: created.credential ?? '',
      completeUrl: created.completeUrl ?? '',
      storagePolicyType: created.storagePolicyType ?? '',
      storagePolicyRelay: created.storagePolicyRelay ?? false,
      expiresAt: created.expires,
      total,
      offset: 0,
      chunkIndex: 0,
      updatedAt: now
    };
    PhotoBackupSessionStore.put(data);
    if (callbacks?.onSessionCreated) {
      callbacks.onSessionCreated(data);
    }
    return data;
  }

  private createSession(
    remotePath: string,
    fileName: string,
    total: number,
    lastModifiedMs: number
  ): Promise<UploadRequestResponse> {
    const request = new ObjectUpload(remotePath, total, fileName, '', lastModifiedMs > 0 ? lastModifiedMs : new Date().getTime());
    return new Promise<UploadRequestResponse>((resolve: (data: UploadRequestResponse) => void,
      reject: (err: Error) => void) => {
      const callback: HttpCallback<UploadRequestResponse> = {
        onSuccess: (data: UploadRequestResponse) => {
          if (!data.sessionId || data.sessionId.length === 0) {
            reject(new Error('创建上传会话失败：sessionId 为空'));
            return;
          }
          resolve(data);
        },
        onFailure: (msg: string) => reject(new Error(msg))
      };
      // 相册备份不做覆盖：同名文件已存在时 create 会失败，backupItem 上层的 remotePhotoExists 已提前拦截
      CloudApi.getUploadUri(request, callback, false);
    });
  }

  private async uploadByChunks(
    itemId: string,
    cachePath: string,
    session: PhotoBackupSessionData,
    total: number,
    callbacks?: PhotoBackupUploadCallbacks
  ): Promise<void> {
    const uploadUrls = session.uploadUrls;
    const relay = session.storagePolicyRelay;
    const storagePolicyType = session.storagePolicyType;
    // 云存储策略（oss）：分片直传预签名 URL + 完成回调，见 uploadOssChunks。
    // 其余云存储（s3/cos/obs/ks3/qiniu 等）完成动作各不相同（s3 系要拼 XML 分片清单、
    // obs 走独立签名），仍未支持，保持原来的显式报错。
    if (uploadUrls.length > 0 && !relay && storagePolicyType !== Constant.STORAGE_POLICY_LOCAL
        && storagePolicyType !== Constant.STORAGE_POLICY_REMOTE) {
      if (storagePolicyType !== Constant.STORAGE_POLICY_OSS) {
        throw new Error(`当前存储策略(${storagePolicyType})需要云存储完成回调，暂不支持移动端分片上传`);
      }
      if ((session.completeUrl ?? '').length === 0) {
        throw new Error(`服务端未返回 ${storagePolicyType} 策略的完成回调地址（completeUrl），无法移动端直传`);
      }
      await this.uploadOssChunks(itemId, cachePath, session, total, callbacks);
      return;
    }
    const chunkSize = session.chunkSize > 0 ? session.chunkSize : total;
    const useRemoteNode = uploadUrls.length === Constant.REMOTE_NODE_UPLOAD_URL_COUNT && !relay
      && storagePolicyType === Constant.STORAGE_POLICY_REMOTE;
    let offset = session.offset;
    let index = session.chunkIndex;
    let lastPersistAt = 0;

    while (offset < total) {
      this.throwIfInterrupted(callbacks, itemId, offset, index);
      const length = Math.min(chunkSize, total - offset);
      const chunkOffset = offset;
      const progressCallback = (uploadedInChunk: number): void => {
        if (callbacks?.onProgress) {
          const current = Math.min(total, chunkOffset + Math.max(0, uploadedInChunk));
          callbacks.onProgress(current);
        }
      };
      // 两条分支都是 native 侧从文件流式读取上传。此前 chunkSize > 0 时走的
      // uploadLocalFileChunk 会把整个分片读进内存（上游还会再 to_vec 一份），
      // Cloudreve 默认 25MB 分片 × 5 并发就是上百 MB 的瞬时占用。
      const uploaded = useRemoteNode
        ? await CloudApi.uploadLocalFileChunkToUrlWithProgress(
          cachePath, uploadUrls[Constant.FIRST_ARRAY_INDEX], session.credential,
          index, chunkOffset, length, progressCallback)
        : await CloudApi.uploadLocalFileChunkWithProgress(
          cachePath, session.sessionId, index, chunkOffset, length, progressCallback);
      // 必须严格校验实际上传字节数，不能"没传够就当传满了"。
      // 原先是 offset += uploaded > 0 ? uploaded : length —— 本地文件比 session 登记的
      // total 短时（媒体库 size 过时，见 backupItem 里的真实大小回填），native 读到文件尾
      // 会返回 0，这里却按 length 把 offset 直接推到 total，循环正常结束、上报 COMPLETED；
      // 而服务端收到的字节数不足声明值，会把文件一直挂在"上传中"、大小 0B，
      // 预览是黑屏。宁可这张明确失败让用户看见，也不要静默产出空文件。
      if (uploaded < length) {
        throw new Error(`分片 ${index} 只上传了 ${uploaded} / ${length} 字节` +
          `（本地文件比登记的 ${total} 字节短），已中止以免在云端留下空文件`);
      }
      offset += uploaded;
      index++;
      if (callbacks?.onProgress) {
        callbacks.onProgress(Math.min(offset, total));
      }
      const now = new Date().getTime();
      if (offset >= total || now - lastPersistAt > Constant.TRANSFER_PERSIST_INTERVAL_MS) {
        PhotoBackupSessionStore.updateProgress(itemId, offset, index);
        lastPersistAt = now;
      }
    }
  }

  /**
   * 云存储策略（oss）的移动端直传：分片 PUT 到会话返回的预签名 URL，全部传完后
   * 请求 completeUrl 触发服务端组装与回调。请求形态与官方前端 OSS 上传器一致
   * （cloudreve/frontend 仓库 Uploader/core/api 的 s3LikeUploadChunk / s3LikeFinishUpload）：
   * - 分片：PUT upload_urls[i]，body 为分片原文，header 仅 content-type: application/octet-stream
   * - 完成：POST completeUrl，不允许携带 body（x-oss-complete-all 与 body 互斥，
   *   否则 400），header 必须与服务端预签名声明完全一致：content-type:
   *   application/octet-stream + x-oss-complete-all: yes（免 XML 分片清单）+
   *   x-oss-forbid-overwrite: true，另显式补 content-length: 0（详见 finishOssUpload
   *   注释的头约束清单）
   * 预签名 URL 已把 partNumber 和签名编进地址，追加任何查询参数都会导致签名校验
   * 失败 —— 所以不能复用 native 的 uploadLocalFileChunkToUrl*（它们会附加 chunk=
   * 参数且用 POST）。分片整块读进内存：备份以照片为主，单分片通常只有几 MB；
   * 超过 chunkSize（默认 25MB）的视频也只是每次一个分片的大小。
   */
  private async uploadOssChunks(
    itemId: string,
    cachePath: string,
    session: PhotoBackupSessionData,
    total: number,
    callbacks?: PhotoBackupUploadCallbacks
  ): Promise<void> {
    const chunkSize = session.chunkSize > 0 ? session.chunkSize : total;
    const chunkCount = Math.ceil(total / chunkSize);
    if (session.uploadUrls.length < chunkCount) {
      throw new Error(`上传会话分片地址不足：需要 ${chunkCount} 片，服务端只给了 ${session.uploadUrls.length} 个`);
    }
    let index = session.chunkIndex;
    let offset = index * chunkSize;
    let lastPersistAt = 0;
    while (offset < total) {
      this.throwIfInterrupted(callbacks, itemId, offset, index);
      const length = Math.min(chunkSize, total - offset);
      if (index >= session.uploadUrls.length) {
        throw new Error(`分片序号越界：index=${index}，会话只有 ${session.uploadUrls.length} 个分片地址`);
      }
      const uploaded = await this.putFileChunkToUrl(cachePath, offset, length, session.uploadUrls[index]);
      if (uploaded < length) {
        // 与 local/remote 路径同一原则：本地文件比登记的 total 短时宁可明确失败，
        // 也不要在云端留下内容残缺的文件
        throw new Error(`分片 ${index} 只上传了 ${uploaded} / ${length} 字节，已中止以免在云端留下坏文件`);
      }
      offset += uploaded;
      index++;
      if (callbacks?.onProgress) {
        callbacks.onProgress(Math.min(offset, total));
      }
      const now = new Date().getTime();
      if (offset >= total || now - lastPersistAt > Constant.TRANSFER_PERSIST_INTERVAL_MS) {
        PhotoBackupSessionStore.updateProgress(itemId, offset, index);
        lastPersistAt = now;
      }
    }
    AppLogger.info(TAG, `all ${index} chunks uploaded, finishing cloud upload`);
    await this.finishOssUpload(session.completeUrl ?? '');
    PhotoBackupSessionStore.updateProgress(itemId, total, index);
  }

  /**
   * 完成回调。这条请求的约束（均已实测/读源码确认）：
   * - 服务端预签名（oss.go Token 的 RequestCommon.Headers）声明了三个头：
   *   Content-Type: application/octet-stream + x-oss-complete-all: yes +
   *   x-oss-forbid-overwrite: true。OSS V4 会把实际携带的 content-type 计入
   *   规范化头，所以这三个必须原样携带：实测少 content-type 或值不符均 403
   *   SignatureDoesNotMatch；三头齐全（即使多带 content-length: 0，该头不参与
   *   签名）返回 200；
   * - OSS 语义：带 x-oss-complete-all 时禁止携带非空 body，否则 400
   *   InvalidArgument ("Should not specify both complete all header and http body")；
   * - OHOS http 的 POST 一律拒绝空 body：空字符串与零长 ArrayBuffer 在 netstack
   *   napi 层 GetRequestBody 就被参数错误拒绝（request_context.cpp "if body is
   *   empty, return false, or curl will wait for body"），所以既不能传空串也不能
   *   传零长 ArrayBuffer —— 必须完全不设置 extraData；
   * - 完全不设置 extraData 时 netstack 不会自动补 Content-Length，而 curl 对无
   *   POSTFIELDS 的 CUSTOMREQUEST POST 也不补，OSS 会回 411 —— 因此显式声明
   *   content-length: 0（该头不参与签名，不影响校验）。
   * 返回 200 即分片组装完成；OSS 随后同步回调 Cloudreve 落库（回调失败时 OSS 回
   * 203 并带错误体，会被下方状态码校验拦下），所以这里结束后文件已可用。
   */
  private async finishOssUpload(completeUrl: string): Promise<void> {
    await this.cloudHttpRequest(http.RequestMethod.POST, completeUrl, undefined,
      {
        'content-type': 'application/octet-stream',
        'content-length': '0',
        'x-oss-complete-all': 'yes',
        'x-oss-forbid-overwrite': 'true'
      });
  }

  /** 把文件 [offset, offset+length) 的内容 PUT 到预签名地址，返回实际发送的字节数。 */
  private async putFileChunkToUrl(cachePath: string, offset: number, length: number,
    url: string): Promise<number> {
    const file = fs.openSync(cachePath, fs.OpenMode.READ_ONLY);
    let readLen = 0;
    let buffer: ArrayBuffer = new ArrayBuffer(0);
    try {
      buffer = new ArrayBuffer(length);
      readLen = fs.readSync(file.fd, buffer, { offset: offset, length: length });
    } finally {
      fs.closeSync(file);
    }
    if (readLen <= 0) {
      return 0;
    }
    if (readLen < length) {
      buffer = buffer.slice(0, readLen);
    }
    await this.cloudHttpRequest(http.RequestMethod.PUT, url, buffer,
      { 'content-type': 'application/octet-stream' });
    return readLen;
  }

  /**
   * 云存储直传的裸 HTTP 请求。预签名把方法、路径（含查询串）都编进了签名，请求
   * 不带任何额外鉴权；OSS 对这类请求只认 200（203 = 完成回调失败，4xx/5xx = 签名
   * 或权限问题），失败时把响应体前 300 字节带出来并落日志，便于定位问题。
   */
  private async cloudHttpRequest(method: http.RequestMethod, url: string,
    body: ArrayBuffer | string | undefined, headers: Record<string, string>): Promise<string> {
    const client = http.createHttp();
    try {
      // body 为 undefined 时不设置 extraData：netstack 对「无 extraData 的 POST」
      // 不走 body 分支，请求不带 body 上行（配合显式 content-length: 0 头）；
      // 一旦把 extraData 设成空串/零长 ArrayBuffer 反而会在 napi 参数校验被拒
      const requestOptions: http.HttpRequestOptions = {
        method: method,
        header: headers,
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: 15000,
        readTimeout: 300000,
        usingCache: false
      };
      if (body !== undefined) {
        requestOptions.extraData = body;
      }
      const response = await client.request(url, requestOptions);
      const code = response.responseCode;
      if (code !== Constant.HTTP_STATUS_OK) {
        const result = response.result;
        const detail = typeof result === 'string' ? result.slice(0, 300) : '';
        const message = `云存储直传失败（${code}）：${detail}`;
        AppLogger.error(TAG, message);
        throw new Error(message);
      }
      return response.result as string;
    } catch (err) {
      // 非 200 的业务失败已在上面记录过；这里兜住网络层异常（DNS/超时/参数错误等）
      if (err instanceof Error && err.message.startsWith('云存储直传失败')) {
        throw err;
      }
      const message = err instanceof Error ? err.message : String(err);
      AppLogger.error(TAG, `云存储直传请求异常（${method}）：${message}`);
      throw err instanceof Error ? err : new Error(String(err));
    } finally {
      client.destroy();
    }
  }

  private deleteSession(remotePath: string, sessionId: string): Promise<void> {
    if (!sessionId || sessionId.length === 0) {
      return Promise.resolve();
    }
    return new Promise<void>((resolve: () => void) => {
      CloudApi.deleteUploadSession(remotePath, sessionId, {
        onSuccess: () => {
          AppLogger.info(TAG, `deleted upload session ${sessionId} @ ${remotePath}`);
          resolve();
        },
        onFailure: (msg: string) => {
          // 服务端可能已经把它清了（404），或者网络不通；下次启动扫孤儿时还会再试
          AppLogger.warn(TAG, `delete upload session failed ${sessionId}: ${msg}`);
          resolve();
        }
      });
    });
  }

  private throwIfInterrupted(callbacks?: PhotoBackupUploadCallbacks,
    itemId?: string, offset?: number, chunkIndex?: number): void {
    if (callbacks?.isCancelRequested && callbacks.isCancelRequested()) {
      throw new PhotoBackupUploadInterrupted(PhotoBackupUploadResult.CANCELED);
    }
    if (callbacks?.isPauseRequested && callbacks.isPauseRequested()) {
      if (itemId !== undefined && offset !== undefined && chunkIndex !== undefined) {
        PhotoBackupSessionStore.updateProgress(itemId, offset, chunkIndex);
      }
      throw new PhotoBackupUploadInterrupted(PhotoBackupUploadResult.PAUSED);
    }
  }
}

const PhotoBackupUploader = new PhotoBackupUploaderImpl();
export default PhotoBackupUploader;
