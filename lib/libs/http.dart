// Port of libs/http.js (HttpService). Same behaviour:
// - Authorization: Bearer <token>, Access: <premium-token> (when valid)
// - 2 minute timeout
// - responses unwrapped to `data.data ?? data`
// - a 401 with a session error code (INVALID_TOKEN / INVALID_ACCESS) removes the
//   token and replaces the route with /login; other 401s (a wrong password, a
//   proxy) must not drop the session
// - error toast with `message.fa` unless errorNotification.show == false
// - no-network toast (NO_CONNECTION_ERROR), also only when errorNotification.show
// - `SILENT` in JS ({ errorNotification: { show: false } }) = `showErrorNotification: false`;
//   background requests (sync, startup fetches) use it, the app works offline
// Errors are thrown as [HttpError] (the JS code rejected with error.response).
import 'package:dio/dio.dart';

import '../config/env.dart';
import '../modules/storage_manager/local_storage.dart';
import '../plugins/toast/toast.dart';

const Map<String, String> axiosDefaultError = {
  'fa': 'خطای ارتباط با سرور',
  'en': 'Server connection error',
};

const Map<String, String> noConnectionError = {
  'fa': 'اتصال به اینترنت برقرار نیست.',
  'en': 'No internet connection',
};

class HttpError implements Exception {
  HttpError({required this.status, this.data, this.url, this.method});
  final int status;
  final dynamic data;
  final String? url;
  final String? method;

  String get message {
    final m = data is Map ? data['message'] : null;
    if (m is Map && m['fa'] != null) return m['fa'].toString();
    if (m is String) return m;
    return axiosDefaultError['fa']!;
  }

  @override
  String toString() => 'HttpError($status, $method $url): $message';
}

/// The server's 401 codes for a missing or invalid token.
const List<String> sessionErrorCodes = ['INVALID_TOKEN', 'INVALID_ACCESS'];

class HttpService {
  HttpService({String? baseURL}) : baseURL = baseURL ?? Env.baseUrl {
    _dio = Dio(BaseOptions(
      baseUrl: this.baseURL,
      connectTimeout: timeout,
      receiveTimeout: timeout,
      sendTimeout: timeout,
      headers: {'Content-Type': 'application/json'},
    ));
    _dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      options.headers.addAll(getAuthHeaders());
      handler.next(options);
    }));
  }

  static const Duration timeout = Duration(minutes: 2);
  final String baseURL;
  late final Dio _dio;

  /// Set by the router: called on 401 (JS: router.replace('/login')).
  static void Function()? onUnauthorized;

  Dio get dio => _dio;

  Map<String, String> getAuthHeaders() {
    final headers = <String, String>{'Content-Type': 'application/json'};
    final token = localStorage.getItem('token');
    if (LocalStorage.isValidToken(token)) headers['Authorization'] = 'Bearer $token';
    final premiumToken = localStorage.getItem('premium-token');
    if (LocalStorage.isValidToken(premiumToken)) headers['Access'] = premiumToken!;
    return headers;
  }

  String getFullUrl(String url) => url.startsWith('http') ? url : '$baseURL$url';

  Future<dynamic> request(
    String method,
    String url, {
    Object? data,
    Map<String, dynamic>? params,
    Map<String, String>? headers,
    bool showErrorNotification = true,
  }) async {
    try {
      final response = await _dio.request<dynamic>(
        url,
        data: data,
        queryParameters: params,
        options: Options(method: method, headers: headers),
      );
      final body = response.data;
      if (body is Map && body.containsKey('data') && body['data'] != null) return body['data'];
      return body;
    } on DioException catch (e) {
      throw _handleError(e, method, url, showErrorNotification);
    }
  }

  HttpError _handleError(DioException e, String method, String url, bool showErrorNotification) {
    final response = e.response;
    // The request never reached the server (offline, timeout)
    if (response == null) {
      if (showErrorNotification) toast.error(noConnectionError['fa']!);
      return HttpError(status: 0, url: url, method: method);
    }
    final error = HttpError(status: response.statusCode ?? 0, data: response.data, url: url, method: method);
    _endSessionIfTokenRejected(error.status, response.data);
    if (showErrorNotification) toast.error(error.message);
    return error;
  }

  void _endSessionIfTokenRejected(int status, dynamic data) {
    final code = data is Map ? data['error_code'] : null;
    if (status != 401 || !sessionErrorCodes.contains(code)) return;
    localStorage.removeItem('token');
    onUnauthorized?.call();
  }

  Future<dynamic> get(String url, {Map<String, dynamic>? params, bool showErrorNotification = true}) =>
      request('GET', url, params: params, showErrorNotification: showErrorNotification);

  Future<dynamic> post(String url, Object? data, {bool showErrorNotification = true}) =>
      request('POST', url, data: data, showErrorNotification: showErrorNotification);

  Future<dynamic> put(String url, Object? data, {bool showErrorNotification = true}) =>
      request('PUT', url, data: data, showErrorNotification: showErrorNotification);

  Future<dynamic> patch(String url, Object? data, {bool showErrorNotification = true}) =>
      request('PATCH', url, data: data, showErrorNotification: showErrorNotification);

  Future<dynamic> delete(String url, {bool showErrorNotification = true}) =>
      request('DELETE', url, showErrorNotification: showErrorNotification);
}

final HttpService httpService = HttpService();
HttpService get http => httpService;
