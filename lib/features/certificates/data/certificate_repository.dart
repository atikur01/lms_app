import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/core_providers.dart';
import '../../../core/network/api_client.dart';

class CertificateModel {
  const CertificateModel({
    required this.id,
    required this.serial,
    required this.courseId,
    required this.studentName,
    required this.courseTitle,
    required this.instructorName,
    required this.issuedAt,
    required this.pdfUrl,
    required this.verifyUrl,
  });

  final String id;
  final String serial;
  final String courseId;
  final String studentName;
  final String courseTitle;
  final String instructorName;
  final DateTime issuedAt;
  final String pdfUrl;
  final String verifyUrl;

  factory CertificateModel.fromJson(Map<String, dynamic> json) {
    return CertificateModel(
      id: (json['id'] ?? '').toString(),
      serial: (json['serial'] ?? '').toString(),
      courseId: (json['courseId'] ?? '').toString(),
      studentName: (json['studentName'] ?? '').toString(),
      courseTitle: (json['courseTitle'] ?? '').toString(),
      instructorName: (json['instructorName'] ?? '').toString(),
      issuedAt:
          DateTime.tryParse((json['issuedAt'] ?? '').toString()) ??
          DateTime.now(),
      pdfUrl: (json['pdfUrl'] ?? '').toString(),
      verifyUrl: (json['verifyUrl'] ?? '').toString(),
    );
  }
}

class CertificateRepository {
  CertificateRepository(this._api);

  final ApiClient _api;

  Future<CertificateModel> requestCertificate(String courseId) {
    return _api.postData(
      '/courses/$courseId/certificate',
      parser: (data) =>
          CertificateModel.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<List<CertificateModel>> getMyCertificates() async {
    final page = await _api.getPaginated(
      '/me/certificates',
      queryParameters: {'page': 1, 'limit': 50},
      fromJson: CertificateModel.fromJson,
    );
    return page.items;
  }
}

final certificateRepositoryProvider = Provider<CertificateRepository>((ref) {
  return CertificateRepository(ref.watch(apiClientProvider));
});

final myCertificatesProvider =
    FutureProvider.autoDispose<List<CertificateModel>>((ref) {
      return ref.watch(certificateRepositoryProvider).getMyCertificates();
    });
