import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:livecore/livecore.dart';
import 'package:simple_live_app/app/log.dart';
import 'package:simple_live_app/app/utils/log_sanitizer.dart';

class CustomLogInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.extra["ts"] = DateTime.now().millisecondsSinceEpoch;
    super.onRequest(options, handler);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    final ts = err.requestOptions.extra["ts"];
    final time = ts is int ? DateTime.now().millisecondsSinceEpoch - ts : -1;
    final safeUrl = LogSanitizer.redactUrl(err.requestOptions.uri.toString());
    final safeQuery = LogSanitizer.redactQueryParameters(err.requestOptions.queryParameters);
    final safeReqHeaders = LogSanitizer.redactHeaders(err.requestOptions.headers);
    final safeRespHeaders = err.response == null ? null : LogSanitizer.redactHeaders(err.response!.headers.map);
    final safeMsg = LogSanitizer.redactText(err.message ?? '');

    if (!kReleaseMode) {
      final safeReqData = LogSanitizer.redactJsonValue(err.requestOptions.data);
      final safeRespData = LogSanitizer.redactJsonValue(err.response?.data);
      Log.e('''【HTTP请求错误-${err.type}】 耗时:${time}ms
$safeMsg

Request Method：${err.requestOptions.method}
Response Code：${err.response?.statusCode}
Request URL：$safeUrl
Request Query：$safeQuery
Request Data：$safeReqData
Request Headers：$safeReqHeaders
Response Headers：$safeRespHeaders
Response Data：$safeRespData''', err.stackTrace);
    } else {
      CoreLog.e('''[HTTP Error] [${err.type}] [Time:${time}ms]
$safeMsg

Request Method：${err.requestOptions.method}
Response Code：${err.response?.statusCode}
Request URL：$safeUrl
Request Query：$safeQuery
Request Headers：$safeReqHeaders
Response Headers：$safeRespHeaders''', err.stackTrace);
    }

    super.onError(err, handler);
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    final ts = response.requestOptions.extra["ts"];
    final time = ts is int ? DateTime.now().millisecondsSinceEpoch - ts : -1;
    final safeUrl = LogSanitizer.redactUrl(response.requestOptions.uri.toString());
    if (!kReleaseMode) {
      final safeQuery = LogSanitizer.redactQueryParameters(response.requestOptions.queryParameters);
      final safeReqData = LogSanitizer.redactJsonValue(response.requestOptions.data);
      final safeReqHeaders = LogSanitizer.redactHeaders(response.requestOptions.headers);
      final safeRespHeaders = LogSanitizer.redactHeaders(response.headers.map);
      final safeRespData = LogSanitizer.redactJsonValue(response.data);
      Log.i(
        '''【HTTP请求响应】 耗时:${time}ms
Request Method：${response.requestOptions.method}
Request Code：${response.statusCode}
Request URL：$safeUrl
Request Query：$safeQuery
Request Data：$safeReqData
Request Headers：$safeReqHeaders
Response Headers：$safeRespHeaders
Response Data：$safeRespData''',
      );
    } else {
      CoreLog.i(
        "[HTTP Response] [time:${time}ms] [${response.statusCode}] $safeUrl",
      );
    }
    super.onResponse(response, handler);
  }
}
