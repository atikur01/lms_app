import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../../core/config/app_config.dart';
import '../data/payment_repository.dart';

class CheckoutWebViewScreen extends ConsumerStatefulWidget {
  const CheckoutWebViewScreen({
    super.key,
    required this.orderId,
    required this.paymentUrl,
    required this.courseTitle,
  });

  final String orderId;
  final String paymentUrl;
  final String courseTitle;

  @override
  ConsumerState<CheckoutWebViewScreen> createState() =>
      _CheckoutWebViewScreenState();
}

class _CheckoutWebViewScreenState extends ConsumerState<CheckoutWebViewScreen> {
  late final WebViewController _controller;
  bool _verifying = false;
  bool _pageLoading = true;

  @override
  void initState() {
    super.initState();
    final url = AppConfig.resolveUrl(widget.paymentUrl);
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            if (mounted) setState(() => _pageLoading = true);
          },
          onPageFinished: (_) {
            if (mounted) setState(() => _pageLoading = false);
          },
          onNavigationRequest: (request) {
            if (request.url.contains('/payments/result')) {
              _verifyOrder();
              return NavigationDecision.prevent;
            }
            return NavigationDecision.navigate;
          },
        ),
      )
      ..loadRequest(Uri.parse(url));
  }

  Future<void> _verifyOrder() async {
    if (_verifying) return;
    setState(() => _verifying = true);
    try {
      final order = await ref
          .read(paymentRepositoryProvider)
          .getOrder(widget.orderId);
      if (mounted) {
        Navigator.pop(context, order.isPaid);
      }
    } catch (_) {
      if (mounted) {
        Navigator.pop(context, false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Checkout • ${widget.courseTitle}',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton(
            onPressed: _verifying ? null : _verifyOrder,
            child: const Text('Check Status'),
          ),
        ],
      ),
      body: _verifying
          ? const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 12),
                  Text('Verifying payment with server...'),
                ],
              ),
            )
          : Stack(
              children: [
                WebViewWidget(controller: _controller),
                if (_pageLoading)
                  const LinearProgressIndicator(minHeight: 3),
              ],
            ),
    );
  }
}
