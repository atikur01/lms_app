import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

typedef AdapterHandler =
    Future<ResponseBody> Function(
      RequestOptions options,
      Uint8List? bodyBytes,
    );

class FakeHttpClientAdapter implements HttpClientAdapter {
  FakeHttpClientAdapter(this.handler);

  AdapterHandler handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    Uint8List? bytes;
    if (requestStream != null) {
      final chunks = <int>[];
      await for (final chunk in requestStream) {
        chunks.addAll(chunk);
      }
      bytes = Uint8List.fromList(chunks);
    }
    return handler(options, bytes);
  }

  @override
  void close({bool force = false}) {}

  static ResponseBody jsonResponse(
    Object body, {
    int statusCode = 200,
    Map<String, List<String>>? headers,
  }) {
    final encoded = jsonEncode(body);
    return ResponseBody.fromString(
      encoded,
      statusCode,
      headers: {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
        ...?headers,
      },
    );
  }

  static ResponseBody emptyResponse({int statusCode = 204}) {
    return ResponseBody.fromString('', statusCode);
  }
}
