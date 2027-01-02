import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';

import '../../models/upload_task.dart';
import '../log/app_log.dart';
import '../network/api_exception.dart';
import '../network/cloudreve_api.dart';
import '../i18n/app_localizations.dart';

/// 上传策略接口。
///
/// 每一种 Cloudreve 存储策略（local / onedrive / s3 / oss / cos / ...）
/// 都可以实现为一个 [UploadStrategy]，在 [UploadManager] 中注册即可。
abstract class UploadStrategy {
  /// 策略唯一 id，会持久化到 [UploadTask.strategyId] 中。
  String get id;

  /// 当前任务是否由该策略处理。
  bool canHandle(UploadTask task);

  /// 上传一个分片。
  ///
  /// 返回分片响应头里的 ETag（S3 类对象存储合并分片时需要），
  /// 不需要 ETag 的策略返回 null。
  Future<String?> uploadChunk({
    required CloudreveApi api,
    required UploadTask task,
    required int index,
    required List<int> bytes,
    required int chunkSize,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  });

  /// 所有分片上传完成后调用；不需要额外完成步骤的策略保持空实现。
  Future<void> completeUpload({
    required CloudreveApi api,
    required UploadTask task,
  }) async {}
}

/// 本地存储 / relay 代理上传。
///
/// Cloudreve 文档说明：local 存储策略，或任意存储策略的 `relay=true` 时，
/// 分片走 Cloudreve 自身接口 `POST /file/upload/{sessionId}/{index}`。
class LocalUploadStrategy extends UploadStrategy {
  @override
  String get id => 'local';

  @override
  bool canHandle(UploadTask task) {
    if (task.relay) return true;
    if (task.storageType.isEmpty) return true;
    final url = task.uploadUrl;
    return url == null || url.isEmpty;
  }

  @override
  Future<String?> uploadChunk({
    required CloudreveApi api,
    required UploadTask task,
    required int index,
    required List<int> bytes,
    required int chunkSize,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) async {
    await api.uploadChunk(
      sessionId: task.sessionId!,
      index: index,
      bytes: bytes,
      cancelToken: cancelToken,
      onSendProgress: onSendProgress,
    );
    return null;
  }
}

/// OneDrive 可恢复上传会话。
///
/// 分片使用 `PUT` 发送到 OneDrive 的 upload session URL，
/// 每个分片必须带 `Content-Range` 头。
/// 所有分片传完后调用 Cloudreve 的 OneDrive 完成回调。
class OneDriveUploadStrategy extends UploadStrategy {
  @override
  String get id => 'onedrive';

  @override
  bool canHandle(UploadTask task) {
    if (task.relay) return false;
    if (task.storageType != 'onedrive') return false;
    final url = task.uploadUrl;
    return url != null && url.isNotEmpty;
  }

  @override
  Future<String?> uploadChunk({
    required CloudreveApi api,
    required UploadTask task,
    required int index,
    required List<int> bytes,
    required int chunkSize,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) async {
    final url = task.uploadUrl!;
    final start = index * chunkSize;
    final end = start + bytes.length - 1;
    final range = 'bytes $start-$end/${task.totalSize}';
    AppLogger.log.d(
      '[OneDrive] 分片 $index range=$range bytes=${bytes.length} '
      'chunkSize=$chunkSize',
    );
    if (bytes.isEmpty || end < start) {
      throw Exception(
        'OneDrive 分片 $index 的 Content-Range 非法：$range',
      );
    }
    final headers = <String, String>{
      'Content-Type': 'application/octet-stream',
      'Content-Range': range,
    };
    if (task.credential != null && task.credential!.isNotEmpty) {
      headers['Authorization'] = task.credential!;
    }

    // 不手写 Content-Length：由 dio 按实际 body 长度生成，
    // 避免与服务端预期不一致时被判定为请求非法。
    final response = await api.dio.put<dynamic>(
      url,
      data: bytes,
      options: Options(
        headers: headers,
        sendTimeout: const Duration(minutes: 10),
        receiveTimeout: const Duration(minutes: 5),
      ),
      cancelToken: cancelToken,
      onSendProgress: onSendProgress,
    );
    if (response.redirects.isNotEmpty) {
      // 重定向后部分头可能丢失，是 Content-Range「消失」的可疑来源。
      AppLogger.log.w(
        '[OneDrive] 分片 $index 响应经过重定向: '
        '${response.redirects.map((r) => '${r.statusCode} ${r.location}').join(' -> ')}',
      );
    }
    return null;
  }

  @override
  Future<void> completeUpload({
    required CloudreveApi api,
    required UploadTask task,
  }) async {
    final key = task.callbackSecret ?? '';
    if (key.isEmpty) {
      throw Exception(tr('OneDrive 上传缺少回调 key'));
    }
    await api.completeOneDriveUpload(
      sessionId: task.sessionId!,
      key: key,
    );
  }
}

/// 通用远程分片策略。
///
/// 适用于把分片直传到第三方存储、并通过 URL query `chunk` 指定分片序号的
/// 远程存储策略。后续如需支持 S3/OSS/COS 等专属协议，建议再新增独立策略。
class RemoteChunkUploadStrategy extends UploadStrategy {
  @override
  String get id => 'remote_chunk';

  @override
  bool canHandle(UploadTask task) {
    if (task.relay) return false;
    // 已有专用协议的存储策略不交给通用远程策略处理，避免被旧 strategyId 抢先匹配。
    const knownSpecific = {
      'onedrive',
      's3',
      'oss',
      'cos',
      'obs',
      'qiniu',
      'upyun',
    };
    if (knownSpecific.contains(task.storageType)) return false;
    final url = task.uploadUrl;
    return url != null && url.isNotEmpty;
  }

  @override
  Future<String?> uploadChunk({
    required CloudreveApi api,
    required UploadTask task,
    required int index,
    required List<int> bytes,
    required int chunkSize,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) async {
    final uploadUrl = task.uploadUrl!;
    final base = Uri.parse(uploadUrl);
    final query = Map<String, String>.from(base.queryParameters);
    query['chunk'] = '$index';
    final url = base.replace(queryParameters: query).toString();
    final headers = <String, String>{
      'Content-Type': 'application/octet-stream',
      'Content-Length': '${bytes.length}',
    };
    if (task.credential != null && task.credential!.isNotEmpty) {
      headers['Authorization'] = task.credential!;
    }

    await api.dio.post(
      url,
      data: bytes,
      options: Options(
        headers: headers,
        sendTimeout: const Duration(minutes: 10),
        receiveTimeout: const Duration(minutes: 5),
      ),
      cancelToken: cancelToken,
      onSendProgress: onSendProgress,
    );
    return null;
  }
}

/// S3 兼容 / 对象存储分片上传策略。
///
/// 对齐官方前端 `sendS3LikeCompleteUpload` 与 Cloudreve 上传文档：
/// 对 S3、KS3、OSS、COS、OBS 等策略，创建会话返回的 `upload_urls`
/// 是「每个分片一个」的预签名 URL（S3 的 UploadPart），分片用 PUT 直传；
/// 全部分片完成后调用 `GET|POST /callback/{policyType}/{sessionId}/{key}`
/// 让服务端完成 MultipartUpload 并落库。
class S3LikeUploadStrategy extends UploadStrategy {
  /// 预签名 URL 专用 Dio：不继承全局 `Authorization: Bearer <JWT>`、
  /// `Accept: application/json` 等头，也不挂日志/鉴权拦截器。
  ///
  /// AWS SigV4 预签名把鉴权放在 query 里；多带一个 Bearer Authorization
  /// 会让部分 S3 兼容实现按 Authorization 头解析签名，直接返回 403
  /// （分片 PUT 可能被容忍，但 CompleteMultipartUpload 常常不行）。
  /// 证书信任仍由全局 HttpOverrides/TlsTrustManager 统一控制。
  static final Dio _presigned = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 15),
        receiveTimeout: const Duration(minutes: 10),
        sendTimeout: const Duration(minutes: 10),
        // 只把 2xx 与 3xx 视为成功，便于取出错误响应体里的 S3 XML。
        validateStatus: (status) => status != null && status < 400,
      ));

  /// 从失败响应里摘出可读的 S3 错误体（XML/JSON/纯文本）。
  static String _errorBody(Object? data) {
    final raw = data?.toString() ?? '';
    if (raw.isEmpty) return '';
    return raw.length > 400 ? '${raw.substring(0, 400)}…' : raw;
  }

  /// 把预签名请求的错误包装成带阶段、状态码与 S3 错误体的信息。
  static Exception _signedError(String stage, Object e) {
    if (e is DioException) {
      final status = e.response?.statusCode;
      final body = _errorBody(e.response?.data);
      return Exception(tr('预签名请求失败（{stage}，HTTP {code}）：{error}', args: {
        'stage': stage,
        'code': status ?? '-',
        'error': body.isNotEmpty ? body : (e.message ?? e.type.name),
      }));
    }
    return Exception(tr('预签名请求失败（{stage}）：{error}',
        args: {'stage': stage, 'error': '$e'}));
  }

  /// 走预签名 URL 的对象存储类型。
  static const _types = {'s3', 'ks3', 'oss', 'cos', 'obs'};

  /// 回调使用 GET 的类型（官方后端 callback 路由定义）；其余用 POST。
  static const _getCallback = {'s3', 'ks3', 'cos'};

  @override
  String get id => 's3_like';

  @override
  bool canHandle(UploadTask task) {
    if (task.relay) return false;
    if (!_types.contains(task.storageType)) return false;
    return task.uploadUrls.isNotEmpty;
  }

  @override
  Future<String?> uploadChunk({
    required CloudreveApi api,
    required UploadTask task,
    required int index,
    required List<int> bytes,
    required int chunkSize,
    CancelToken? cancelToken,
    ProgressCallback? onSendProgress,
  }) async {
    if (index >= task.uploadUrls.length) {
      throw Exception(tr(
        '存储策略只提供了 {count} 个上传地址，无法上传第 {index} 个分片',
        args: {'count': task.uploadUrls.length, 'index': index + 1},
      ));
    }
    final url = task.uploadUrls[index];
    AppLogger.log.d(
      '[S3Like] 分片 $index/${task.uploadUrls.length} PUT ${Uri.parse(url).host}',
    );
    // 预签名 URL 的鉴权信息在 query 里，不注入 Authorization 等额外头；
    // 只覆盖全局 Dio 默认的两个头，避免 application/json 污染签名校验。
    late Response<dynamic> response;
    try {
      response = await _presigned.put<dynamic>(
        url,
        data: bytes,
        options: Options(
          headers: const {'Content-Type': 'application/octet-stream'},
          sendTimeout: const Duration(minutes: 10),
          receiveTimeout: const Duration(minutes: 5),
        ),
        cancelToken: cancelToken,
        onSendProgress: onSendProgress,
      );
    } catch (e) {
      if (e is DioException && CancelToken.isCancel(e)) rethrow;
      throw _signedError(tr('上传分片 {index}', args: {'index': index + 1}), e);
    }
    // S3 CompleteMultipartUpload 需要每个分片的 ETag；不同兼容实现可能
    // 用 ETag 或 x-amz-etag 等响应头名。
    final etag = response.headers.value('etag') ??
        response.headers.value('x-amz-etag') ??
        response.headers.value('x-amz-meta-etag') ??
        '';
    if (etag.isEmpty) {
      throw Exception(tr('分片上传成功但服务端未返回 ETag，无法合并分片'));
    }
    return etag;
  }

  @override
  Future<void> completeUpload({
    required CloudreveApi api,
    required UploadTask task,
  }) async {
    // 官方流程：先向预签名 completeURL POST CompleteMultipartUpload XML，
    // 合并所有分片后，再通知 Cloudreve 回调落库。
    final completeURL = task.completeURL ?? '';
    if (completeURL.isEmpty) {
      throw Exception(tr('上传会话缺少合并分片地址'));
    }
    if (task.etags.length < task.uploadedChunks) {
      throw Exception(tr('分片 ETag 记录不完整，请重新上传'));
    }
    final xml = StringBuffer('<CompleteMultipartUpload>');
    for (var i = 0; i < task.uploadedChunks; i++) {
      final etag = _xmlEscape(task.etags[i]);
      xml.write('<Part><PartNumber>${i + 1}</PartNumber>'
          '<ETag>$etag</ETag></Part>');
    }
    xml.write('</CompleteMultipartUpload>');
    final uri = Uri.parse(completeURL);
    // SigV4 预签名的签名覆盖「方法 + URL 参数 + X-Amz-SignedHeaders 列出的头」。
    // 分片 PUT 能成功、合并 POST 却 SignatureDoesNotMatch，通常就是
    // completeURL 签入了 content-type（或值不同于 application/xml）。
    // 这里读出签入的头，按最可能的值依次尝试，且用 dart:io 精确控制
    // 请求头（不附加 Accept / User-Agent / Accept-Encoding / Bearer）。
    final signed = uri.queryParameters['X-Amz-SignedHeaders'] ?? '';
    final signedHeaders = signed
        .toLowerCase()
        .split(';')
        .where((s) => s.isNotEmpty)
        .toSet();
    final signsContentType = signedHeaders.contains('content-type');
    final candidates = signsContentType
        ? <String?>['application/octet-stream', 'application/xml', null]
        : <String?>[null, 'application/xml', 'application/octet-stream'];
    final body = xml.toString();
    final attempts = <String>[];
    var merged = false;
    // S3 标准的 CompleteMultipartUpload 是 POST，但个别兼容实现/签发逻辑
    // 用 PUT；方法也是签名的一部分，所以一并纳入候选。
    outer:
    for (final method in const ['POST', 'PUT']) {
      for (final contentType in candidates) {
        final tag = '$method / ${contentType ?? '无 Content-Type'}';
        late _CompleteResult result;
        try {
          result = await _postComplete(uri, body, contentType,
              method: method);
        } catch (e) {
          attempts.add('$tag: $e');
          continue;
        }
        if (result.status >= 200 &&
            result.status < 300 &&
            !result.body.contains('<Error>')) {
          merged = true;
          break outer;
        }
        attempts.add('$tag: HTTP ${result.status} '
            '${_errorBody(result.body)}');
      }
    }
    if (!merged) {
      throw Exception(tr('合并分片失败（已尝试 {count} 种请求头，'
          'X-Amz-SignedHeaders={headers}）：{error}', args: {
        'count': attempts.length,
        'headers': signed.isEmpty ? '未知' : signed,
        'error': attempts.join(' | '),
      }));
    }
    final key = task.callbackSecret ?? '';
    if (key.isEmpty) throw Exception(tr('对象存储上传缺少回调 key'));
    try {
      await api.completeS3LikeUpload(
        policyType: task.storageType,
        sessionId: task.sessionId!,
        key: key,
        useGet: _getCallback.contains(task.storageType),
      );
    } on ApiException catch (e) {
      // Cloudreve 在回调处理异常时常返回 {"code":-1,"msg":""}，
      // 这里补上阶段信息，避免界面只剩一个 error(-1)。
      throw Exception(tr('完成上传回调失败（code {code}）：{error}',
          args: {'code': e.code, 'error': e.message}));
    } catch (e) {
      throw Exception(tr('完成上传回调失败：{error}', args: {'error': '$e'}));
    }
  }
}



/// 合并分片的原始响应。
class _CompleteResult {
  final int status;
  final String body;

  const _CompleteResult(this.status, this.body);
}

/// 向预签名 completeURL 发合并请求，精确控制参与签名的请求头。
///
/// 用 dart:io 而非 Dio：Dio/HttpClient 会自动附加 Accept-Encoding、
/// User-Agent、Accept 等头，若服务端把这些头签进去就会
/// SignatureDoesNotMatch；这里全部清掉，只保留签名要求的最小集合
/// 与自动生成的 Host / Content-Length。
Future<_CompleteResult> _postComplete(
    Uri uri, String xml, String? contentType,
    {String method = 'POST'}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  try {
    final request = await client.openUrl(method, uri);
    request.headers.removeAll('accept-encoding');
    request.headers.removeAll('user-agent');
    request.headers.removeAll('accept');
    if (contentType != null) {
      request.headers.set('content-type', contentType);
    }
    final bytes = utf8.encode(xml);
    // 必须显式设置长度，否则 dart:io 会用 chunked 传输，S3 不接受。
    request.contentLength = bytes.length;
    request.add(bytes);
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    return _CompleteResult(response.statusCode, body);
  } finally {
    client.close(force: true);
  }
}

/// XML 文本转义（ETag 一般只有引号和十六进制字符，仍做防御）。
String _xmlEscape(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;');
