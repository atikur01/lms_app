import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/di/core_providers.dart';
import '../../../core/errors/api_error.dart';
import '../../../core/network/ws_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../auth/presentation/auth_controller.dart';
import '../data/chat_repository.dart';
import '../data/message_model.dart';

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository(
    ref.watch(apiClientProvider),
    ref.watch(appDatabaseProvider),
  );
});

class CourseChatScreen extends ConsumerStatefulWidget {
  const CourseChatScreen({super.key, required this.courseId});

  final String courseId;

  @override
  ConsumerState<CourseChatScreen> createState() => _CourseChatScreenState();
}

class _CourseChatScreenState extends ConsumerState<CourseChatScreen> {
  final _textController = TextEditingController();
  final _scrollController = ScrollController();
  final _uuid = const Uuid();

  late final WsClient _wsClient;
  List<ChatMessageModel> _messages = [];
  bool _loading = true;
  bool _sending = false;
  String? _typingUser;
  Timer? _typingClearTimer;
  Timer? _typingThrottle;
  StreamSubscription<WsEvent>? _wsSub;
  StreamSubscription<WsConnectionState>? _wsStateSub;

  @override
  void initState() {
    super.initState();
    _wsClient = ref.read(wsClientProvider);
    _initChat();
  }

  @override
  void dispose() {
    _wsClient.unsubscribeCourse(widget.courseId);
    _wsSub?.cancel();
    _wsStateSub?.cancel();
    _typingClearTimer?.cancel();
    _typingThrottle?.cancel();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _initChat() async {
    final repo = ref.read(chatRepositoryProvider);
    final cached = await repo.getCachedMessages(widget.courseId);
    if (mounted) {
      setState(() {
        _messages = cached;
        _loading = false;
      });
      _scrollToBottom();
    }

    final ws = ref.read(wsClientProvider);
    ws.subscribeCourse(widget.courseId);
    _wsSub = ws.events.listen(_handleWsEvent);
    _wsStateSub = ws.stateStream.listen((state) {
      if (state == WsConnectionState.authenticated) {
        unawaited(_fetchMissedMessages());
      }
    });

    await _fetchLatest();
  }

  Future<void> _fetchLatest() async {
    if (!ref.read(connectivityServiceProvider).isOnline) return;
    try {
      final repo = ref.read(chatRepositoryProvider);
      await repo.fetchMessages(courseId: widget.courseId, limit: 50);
      final merged = await repo.getCachedMessages(widget.courseId);
      if (mounted) {
        setState(() => _messages = merged);
        _scrollToBottom();
      }
    } catch (_) {}
  }

  Future<void> _fetchMissedMessages() async {
    if (!ref.read(connectivityServiceProvider).isOnline || _messages.isEmpty) {
      return;
    }
    try {
      final lastSeq = _messages
          .map((m) => m.seq)
          .fold<int>(0, (a, b) => a > b ? a : b);
      final repo = ref.read(chatRepositoryProvider);
      await repo.fetchMessages(
        courseId: widget.courseId,
        after: lastSeq,
        limit: 50,
      );
      final merged = await repo.getCachedMessages(widget.courseId);
      if (mounted) {
        setState(() => _messages = merged);
        _scrollToBottom();
      }
    } catch (_) {}
  }

  void _handleWsEvent(WsEvent event) {
    final data = event.data;
    if (data == null) return;
    if (event.type == 'message.created' &&
        data['courseId']?.toString() == widget.courseId) {
      final msg = ChatMessageModel.fromJson(data);
      unawaited(ref.read(chatRepositoryProvider).cacheMessages([msg]));
      if (mounted) {
        setState(() {
          final exists = _messages.any(
            (m) => m.id == msg.id || m.clientId == msg.clientId,
          );
          if (!exists) {
            _messages = [..._messages, msg]
              ..sort((a, b) => a.seq.compareTo(b.seq));
          }
        });
        _scrollToBottom();
      }
    } else if (event.type == 'message.deleted' &&
        data['courseId']?.toString() == widget.courseId) {
      final deletedId = data['id']?.toString() ?? '';
      unawaited(
        ref.read(chatRepositoryProvider).deleteCachedMessage(deletedId),
      );
      if (mounted) {
        setState(() {
          _messages = _messages.where((m) => m.id != deletedId).toList();
        });
      }
    } else if (event.type == 'typing' &&
        data['courseId']?.toString() == widget.courseId) {
      final myId = ref.read(authControllerProvider).user?.id;
      if (data['userId']?.toString() == myId) return;
      _typingClearTimer?.cancel();
      if (mounted) {
        setState(() => _typingUser = data['userName']?.toString());
      }
      _typingClearTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _typingUser = null);
      });
    }
  }

  Future<void> _send() async {
    final body = _textController.text.trim();
    if (body.isEmpty || _sending) return;
    if (!ref.read(connectivityServiceProvider).isOnline) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('You are offline. Reconnect to send messages.'),
        ),
      );
      return;
    }
    _textController.clear();
    final clientId = _uuid.v4();
    setState(() => _sending = true);
    try {
      final msg = await ref
          .read(chatRepositoryProvider)
          .sendMessage(
            courseId: widget.courseId,
            body: body,
            clientId: clientId,
          );
      if (mounted) {
        setState(() {
          if (!_messages.any((m) => m.id == msg.id)) {
            _messages = [..._messages, msg]
              ..sort((a, b) => a.seq.compareTo(b.seq));
          }
        });
        _scrollToBottom();
      }
    } on AppException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.userFriendlyMessage)),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final myUserId = ref.watch(authControllerProvider).user?.id ?? '';

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Course Discussion'),
            if (_typingUser != null)
              Text(
                '$_typingUser is typing...',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.secondary,
                ),
              ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _messages.isEmpty
                ? const EmptyStateView(
                    icon: Icons.forum_outlined,
                    title: 'Start the conversation',
                    subtitle:
                        'Ask questions and discuss lessons with classmates and your instructor.',
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: AppSpacing.pagePadding,
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final msg = _messages[index];
                      final isMe = msg.userId == myUserId;
                      return Align(
                        alignment: isMe
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          constraints: const BoxConstraints(maxWidth: 290),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: isMe
                                ? AppColors.primary
                                : Theme.of(context).colorScheme.surface,
                            borderRadius: BorderRadius.circular(14),
                            border: isMe
                                ? null
                                : Border.all(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.outline,
                                  ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (!isMe) ...[
                                Text(
                                  msg.userName,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                              ],
                              Text(
                                msg.body,
                                style: TextStyle(
                                  color: isMe
                                      ? Colors.white
                                      : Theme.of(
                                          context,
                                        ).colorScheme.onSurface,
                                  fontSize: 14,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                Formatters.relativeTime(msg.createdAt),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: isMe
                                      ? Colors.white70
                                      : Theme.of(
                                          context,
                                        ).colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                border: Border(
                  top: BorderSide(color: Theme.of(context).colorScheme.outline),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _textController,
                      minLines: 1,
                      maxLines: 3,
                      onChanged: (_) {
                        if (_typingThrottle?.isActive ?? false) return;
                        ref
                            .read(wsClientProvider)
                            .sendTyping(widget.courseId);
                        _typingThrottle = Timer(
                          const Duration(seconds: 2),
                          () {},
                        );
                      },
                      decoration: const InputDecoration(
                        hintText: 'Write a message...',
                        contentPadding: EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
