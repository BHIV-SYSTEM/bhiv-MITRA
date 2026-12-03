import 'dart:convert';
import 'package:http/http.dart' as http;
import 'constants.dart';
import 'auth_storage.dart';

class ApiClient {
  final AuthStorage _authStorage;

  ApiClient({AuthStorage? authStorage}) : _authStorage = authStorage ?? AuthStorage();

  Future<Map<String, String>> _getHeaders({bool includeAuth = true}) async {
    final headers = {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };

    if (includeAuth) {
      final token = await _authStorage.getToken();
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    }
    return headers;
  }

  Future<http.Response> post(
    String endpoint, {
    Map<String, dynamic>? body,
    bool includeAuth = true,
  }) async {
    final url = Uri.parse('${MitraConstants.baseApiUrl}$endpoint');
    final headers = await _getHeaders(includeAuth: includeAuth);

    try {
      final response = await http
          .post(url, headers: headers, body: jsonEncode(body ?? {}))
          .timeout(const Duration(seconds: 45));
      return response;
    } catch (e) {
      throw ApiException(statusCode: 0, message: 'Connection error: $e');
    }
  }

  Future<http.Response> get(
    String endpoint, {
    Map<String, String>? queryParams,
    bool includeAuth = true,
  }) async {
    var url = Uri.parse('${MitraConstants.baseApiUrl}$endpoint');
    if (queryParams != null && queryParams.isNotEmpty) {
      url = url.replace(queryParameters: queryParams);
    }
    final headers = await _getHeaders(includeAuth: includeAuth);

    try {
      final response = await http.get(url, headers: headers).timeout(const Duration(seconds: 25));
      return response;
    } catch (e) {
      throw ApiException(statusCode: 0, message: 'Connection error: $e');
    }
  }

  Future<http.Response> delete(
    String endpoint, {
    Map<String, String>? queryParams,
    bool includeAuth = true,
  }) async {
    var url = Uri.parse('${MitraConstants.baseApiUrl}$endpoint');
    if (queryParams != null && queryParams.isNotEmpty) {
      url = url.replace(queryParameters: queryParams);
    }
    final headers = await _getHeaders(includeAuth: includeAuth);

    try {
      final response = await http.delete(url, headers: headers).timeout(const Duration(seconds: 25));
      return response;
    } catch (e) {
      throw ApiException(statusCode: 0, message: 'Connection error: $e');
    }
  }
}

class ApiException implements Exception {
  final int statusCode;
  final String message;

  ApiException({required this.statusCode, required this.message});

  @override
  String toString() => 'ApiException [$statusCode]: $message';
}
