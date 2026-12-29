import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/core_providers.dart';
import '../../../core/network/api_client.dart';

class OrderModel {
  const OrderModel({
    required this.id,
    required this.courseId,
    required this.courseTitle,
    required this.amount,
    required this.currency,
    required this.provider,
    required this.status,
    required this.paidAt,
    required this.createdAt,
  });

  final String id;
  final String courseId;
  final String courseTitle;
  final int amount;
  final String currency;
  final String provider;
  final String status;
  final DateTime? paidAt;
  final DateTime createdAt;

  bool get isPaid => status == 'paid';

  factory OrderModel.fromJson(Map<String, dynamic> json) {
    return OrderModel(
      id: (json['id'] ?? '').toString(),
      courseId: (json['courseId'] ?? '').toString(),
      courseTitle: (json['courseTitle'] ?? '').toString(),
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      currency: (json['currency'] ?? 'BDT').toString(),
      provider: (json['provider'] ?? 'mock').toString(),
      status: (json['status'] ?? 'pending').toString(),
      paidAt: DateTime.tryParse((json['paidAt'] ?? '').toString()),
      createdAt:
          DateTime.tryParse((json['createdAt'] ?? '').toString()) ??
          DateTime.now(),
    );
  }
}

class CheckoutPayload {
  const CheckoutPayload({required this.order, required this.paymentUrl});

  final OrderModel order;
  final String paymentUrl;

  factory CheckoutPayload.fromJson(Map<String, dynamic> json) {
    return CheckoutPayload(
      order: OrderModel.fromJson(
        Map<String, dynamic>.from(json['order'] as Map),
      ),
      paymentUrl: (json['paymentUrl'] ?? '').toString(),
    );
  }
}

class PaymentRepository {
  PaymentRepository(this._api);

  final ApiClient _api;

  Future<CheckoutPayload> startCheckout(String courseId) {
    return _api.postData(
      '/courses/$courseId/checkout',
      parser: (data) =>
          CheckoutPayload.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<OrderModel> getOrder(String orderId) {
    return _api.getData(
      '/orders/$orderId',
      parser: (data) =>
          OrderModel.fromJson(Map<String, dynamic>.from(data as Map)),
    );
  }

  Future<List<OrderModel>> getMyOrders() async {
    final page = await _api.getPaginated(
      '/me/orders',
      queryParameters: {'page': 1, 'limit': 50},
      fromJson: OrderModel.fromJson,
    );
    return page.items;
  }
}

final paymentRepositoryProvider = Provider<PaymentRepository>((ref) {
  return PaymentRepository(ref.watch(apiClientProvider));
});

final myOrdersProvider = FutureProvider.autoDispose<List<OrderModel>>((ref) {
  return ref.watch(paymentRepositoryProvider).getMyOrders();
});
