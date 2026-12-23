import 'package:dio/dio.dart';

/// 站点要求用户验证，异常中仅保留站点地址
class SourceVerificationRequired extends DioException {
  SourceVerificationRequired._(RequestOptions options) : super(requestOptions: options, message: 'Site verification required');

  factory SourceVerificationRequired(Uri uri) => SourceVerificationRequired._(RequestOptions(path: uri.origin));
}

/// 识别图源请求收到的站点验证响应
class SourceVerificationInterceptor extends Interceptor {
  const SourceVerificationInterceptor();

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final error = _verificationError(response);
    if (error != null) return handler.reject(error);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final error = _verificationError(err.response);
    if (error != null) return handler.reject(error);
    handler.next(err);
  }

  SourceVerificationRequired? _verificationError(Response? response) {
    if (response == null || response.headers['cf-mitigated']?.firstOrNull != 'challenge') return null;
    return SourceVerificationRequired(response.realUri);
  }
}
