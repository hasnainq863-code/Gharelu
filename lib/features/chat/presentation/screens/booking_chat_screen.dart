import 'package:flutter/material.dart';

import '../../../../shared/widgets/loading/servly_loading.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../core/di/service_locator.dart';
import '../../../../shared/widgets/customer/servly_customer_ui.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../domain/chat_message.dart';
import '../controllers/booking_chat_controller.dart';

class BookingChatScreen extends StatefulWidget {
  const BookingChatScreen({required this.bookingId, super.key});

  final String bookingId;

  @override
  State<BookingChatScreen> createState() => _BookingChatScreenState();
}

class _BookingChatScreenState extends State<BookingChatScreen> {
  final TextEditingController _messageController = TextEditingController();

  late final BookingChatController _controller;
  late final AuthController _authController;

  // ==========================================================================
  // LIFECYCLE
  // ==========================================================================

  @override
  void initState() {
    super.initState();

    _controller = serviceLocator<BookingChatController>();

    _authController = serviceLocator<AuthController>();

    _controller.addListener(_onControllerChanged);

    _listenForMessages();
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);

    _controller.dispose();

    _messageController.dispose();

    super.dispose();
  }

  // ==========================================================================
  // CHAT
  // ==========================================================================

  void _listenForMessages() {
    final userId = _authController.currentUser?.uid;

    if (userId == null || userId.trim().isEmpty) {
      return;
    }

    _controller.start(bookingId: widget.bookingId, userId: userId);
  }

  void _onControllerChanged() {
    if (!mounted) {
      return;
    }

    setState(() {});
  }

  // ==========================================================================
  // SEND
  // ==========================================================================

  Future<void> _sendMessage() async {
    if (_controller.isSending) {
      return;
    }

    final senderId = _authController.currentUser?.uid;

    if (senderId == null || senderId.trim().isEmpty) {
      _showMessage('Your session is unavailable. Sign in again.');

      return;
    }

    final text = _messageController.text.trim();

    if (text.isEmpty) {
      return;
    }

    final error = await _controller.send(text);

    if (!mounted) {
      return;
    }

    if (error == null) {
      _messageController.clear();
    } else {
      _showMessage(error);
    }
  }

  // ==========================================================================
  // FEEDBACK
  // ==========================================================================

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  // ==========================================================================
  // BUILD
  // ==========================================================================

  @override
  Widget build(BuildContext context) {
    final currentUser = _authController.currentUser;

    final currentUserId = currentUser?.uid;

    final isWorker = currentUser?.isWorkerMode ?? false;

    final messages = _controller.messages;

    final errorMessage = _controller.errorMessage;

    return Scaffold(
      resizeToAvoidBottomInset: true,

      backgroundColor: isWorker
          ? Colors.transparent
          : AppColors.customerBackground,

      body: ServlyBackground(
        customerStyle: !isWorker,

        child: SafeArea(
          child: Column(
            children: <Widget>[
              // ==============================================================
              // HEADER
              // ==============================================================
              _ChatHeader(
                isWorker: isWorker,
                onBack: () {
                  Navigator.maybePop(context);
                },
              ),

              const SizedBox(height: 8),

              // ==============================================================
              // SAFETY NOTICE
              // ==============================================================
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: isWorker
                      ? 16
                      : ServlyCustomerMetrics.pageHorizontal,
                ),
                child: _SafetyNotice(isWorker: isWorker),
              ),

              const SizedBox(height: 5),

              // ==============================================================
              // MESSAGES
              // ==============================================================
              Expanded(
                child: _controller.isLoading && messages.isEmpty
                    ? _ChatLoading(isWorker: isWorker)
                    : errorMessage != null && messages.isEmpty
                    ? _ChatError(
                        isWorker: isWorker,
                        message: errorMessage,
                        onRetry: _listenForMessages,
                      )
                    : messages.isEmpty
                    ? _EmptyChat(isWorker: isWorker)
                    : ListView.builder(
                        reverse: true,

                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,

                        physics: const BouncingScrollPhysics(),

                        padding: const EdgeInsets.fromLTRB(16, 13, 16, 16),

                        itemCount: messages.length,

                        itemBuilder: (context, index) {
                          final message = messages[index];

                          final showDate = _shouldShowDateHeader(
                            messages,
                            index,
                          );

                          return Column(
                            children: <Widget>[
                              if (showDate) ...<Widget>[
                                _DateSeparator(
                                  date: message.createdAt,
                                  isWorker: isWorker,
                                ),

                                const SizedBox(height: 12),
                              ],

                              _MessageBubble(
                                message: message,
                                isMine: message.senderId == currentUserId,
                                isWorker: isWorker,
                              ),
                            ],
                          );
                        },
                      ),
              ),

              // ==============================================================
              // INLINE ERROR
              // ==============================================================
              if (errorMessage != null && messages.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: _InlineError(
                    isWorker: isWorker,
                    message: errorMessage,
                    onRetry: _listenForMessages,
                  ),
                ),

              // ==============================================================
              // COMPOSER
              // ==============================================================
              _MessageComposer(
                controller: _messageController,
                isSending: _controller.isSending,
                isWorker: isWorker,
                onSend: _sendMessage,
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // DATE SEPARATOR
  // ==========================================================================

  bool _shouldShowDateHeader(List<ChatMessage> messages, int index) {
    if (index == messages.length - 1) {
      return true;
    }

    final current = messages[index].createdAt.toLocal();

    final older = messages[index + 1].createdAt.toLocal();

    return !_sameDay(current, older);
  }

  bool _sameDay(DateTime first, DateTime second) {
    return first.year == second.year &&
        first.month == second.month &&
        first.day == second.day;
  }
}

// ============================================================================
// CHAT HEADER
// ============================================================================

class _ChatHeader extends StatelessWidget {
  const _ChatHeader({required this.isWorker, required this.onBack});

  final bool isWorker;

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final primary = isWorker ? AppColors.primary : AppColors.customerPrimary;

    final primaryText = isWorker
        ? AppColors.textPrimary
        : AppColors.customerTextPrimary;

    final secondaryText = isWorker
        ? AppColors.textSecondary
        : AppColors.customerTextSecondary;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        isWorker ? 16 : ServlyCustomerMetrics.pageHorizontal,
        10,
        isWorker ? 16 : ServlyCustomerMetrics.pageHorizontal,
        0,
      ),

      child: Row(
        children: <Widget>[
          // ==================================================================
          // BACK
          // ==================================================================
          ServlyGlassIconButton(
            icon: Icons.arrow_back_ios_new_rounded,
            customerStyle: !isWorker,
            size: 45,
            tooltip: 'Go back',
            onPressed: onBack,
          ),

          const SizedBox(width: 10),

          // ==================================================================
          // HEADER CARD
          // ==================================================================
          Expanded(
            child: ServlyGlassSurface(
              level: isWorker
                  ? ServlyGlassLevel.liquid
                  : ServlyGlassLevel.customerLiquid,

              radius: isWorker ? 21 : ServlyCustomerMetrics.liquidRadius,
              blur: isWorker ? 23 : ServlyCustomerMetrics.liquidBlur,

              padding: const EdgeInsets.fromLTRB(11, 8, 12, 8),

              child: Row(
                children: <Widget>[
                  // ==========================================================
                  // CHAT ICON
                  // ==========================================================
                  Container(
                    width: 39,
                    height: 39,

                    decoration: BoxDecoration(
                      shape: BoxShape.circle,

                      gradient: isWorker
                          ? AppGradients.primary
                          : AppGradients.customerButton,

                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.78),
                      ),

                      boxShadow: isWorker
                          ? AppShadows.blueGlow
                          : AppShadows.customerGlow,
                    ),

                    child: const Icon(
                      Icons.chat_bubble_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                  ),

                  const SizedBox(width: 10),

                  // ==========================================================
                  // TITLE
                  // ==========================================================
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,

                      mainAxisSize: MainAxisSize.min,

                      children: <Widget>[
                        Text(
                          'Booking Chat',

                          maxLines: 1,

                          overflow: TextOverflow.ellipsis,

                          style: theme.textTheme.titleMedium?.copyWith(
                            color: primaryText,
                            fontSize: isWorker ? 14.5 : 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                        ),

                        const SizedBox(height: 2),

                        Row(
                          children: <Widget>[
                            Container(
                              width: 6,
                              height: 6,

                              decoration: BoxDecoration(
                                shape: BoxShape.circle,

                                color: primary,

                                boxShadow: <BoxShadow>[
                                  BoxShadow(
                                    color: primary.withValues(alpha: 0.35),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(width: 5),

                            Expanded(
                              child: Text(
                                isWorker
                                    ? 'Private customer conversation'
                                    : 'Private worker conversation',

                                maxLines: 1,

                                overflow: TextOverflow.ellipsis,

                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: secondaryText,
                                  fontSize: isWorker ? 9.5 : 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(width: 6),

                  // ==========================================================
                  // LOCK
                  // ==========================================================
                  Container(
                    width: 31,
                    height: 31,

                    decoration: BoxDecoration(
                      shape: BoxShape.circle,

                      color: primary.withValues(alpha: 0.07),

                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.62),
                      ),
                    ),

                    child: Icon(
                      Icons.lock_outline_rounded,
                      size: 15,
                      color: primary,
                    ),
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

// ============================================================================
// SAFETY NOTICE
// ============================================================================

class _SafetyNotice extends StatelessWidget {
  const _SafetyNotice({required this.isWorker});

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    final primary = isWorker ? AppColors.primary : AppColors.customerPrimary;

    final secondaryText = isWorker
        ? AppColors.textSecondary
        : AppColors.customerTextSecondary;

    return ServlyGlassSurface(
      level: isWorker ? ServlyGlassLevel.card : ServlyGlassLevel.customerCard,

      radius: isWorker ? 17 : ServlyCustomerMetrics.compactCardRadius,
      blur: isWorker ? 14 : ServlyCustomerMetrics.cardBlur,
      animateBorder: false,

      padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),

      child: Row(
        children: <Widget>[
          Container(
            width: 30,
            height: 30,

            decoration: BoxDecoration(
              shape: BoxShape.circle,

              color: primary.withValues(alpha: 0.08),
            ),

            child: Icon(Icons.shield_outlined, size: 16, color: primary),
          ),

          const SizedBox(width: 9),

          Expanded(
            child: Text(
              'Keep communication in Servly and do not share phone numbers.',

              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: secondaryText,
                fontSize: isWorker ? 10.2 : 11.5,
                height: 1.35,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// DATE SEPARATOR
// ============================================================================

class _DateSeparator extends StatelessWidget {
  const _DateSeparator({required this.date, required this.isWorker});

  final DateTime date;

  final bool isWorker;

  String _label(BuildContext context) {
    final local = date.toLocal();

    final now = DateTime.now();

    final today = DateTime(now.year, now.month, now.day);

    final messageDay = DateTime(local.year, local.month, local.day);

    final difference = today.difference(messageDay).inDays;

    if (difference == 0) {
      return 'Today';
    }

    if (difference == 1) {
      return 'Yesterday';
    }

    return MaterialLocalizations.of(context).formatMediumDate(local);
  }

  @override
  Widget build(BuildContext context) {
    final textColor = isWorker
        ? AppColors.textSecondary
        : AppColors.customerTextSecondary;

    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),

        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),

          color: Colors.white.withValues(alpha: isWorker ? 0.32 : 0.38),

          border: Border.all(color: Colors.white.withValues(alpha: 0.62)),
        ),

        child: Text(
          _label(context),

          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: textColor,
            fontSize: isWorker ? 9.5 : 10.3,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// MESSAGE BUBBLE
// ============================================================================

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.isMine,
    required this.isWorker,
  });

  final ChatMessage message;

  final bool isMine;
  final bool isWorker;

  String get _formattedTime {
    final local = message.createdAt.toLocal();

    final hour = local.hour.toString().padLeft(2, '0');

    final minute = local.minute.toString().padLeft(2, '0');

    return '$hour:$minute';
  }

  bool get _readByOther {
    return message.readBy.length > 1;
  }

  @override
  Widget build(BuildContext context) {
    final primary = isWorker ? AppColors.primary : AppColors.customerPrimary;

    final incomingText = isWorker
        ? AppColors.textPrimary
        : AppColors.customerTextPrimary;

    final incomingMuted = isWorker
        ? AppColors.textMuted
        : AppColors.customerTextMuted;

    final maxWidth = MediaQuery.sizeOf(context).width * 0.76;

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,

      child: Container(
        constraints: BoxConstraints(maxWidth: maxWidth.clamp(220.0, 330.0)),

        margin: const EdgeInsets.only(bottom: 8),

        padding: const EdgeInsets.fromLTRB(13, 10, 11, 7),

        decoration: BoxDecoration(
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(18),

            topRight: const Radius.circular(18),

            bottomLeft: Radius.circular(isMine ? 18 : 5),

            bottomRight: Radius.circular(isMine ? 5 : 18),
          ),

          gradient: isMine
              ? isWorker
                    ? AppGradients.primary
                    : AppGradients.customerButton
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: <Color>[
                    Colors.white.withValues(alpha: isWorker ? 0.72 : 0.80),

                    primary.withValues(alpha: isWorker ? 0.07 : 0.08),

                    Colors.white.withValues(alpha: 0.68),
                  ],
                ),

          border: Border.all(
            color: isMine
                ? Colors.white.withValues(alpha: 0.52)
                : Colors.white.withValues(alpha: 0.86),
          ),

          boxShadow: <BoxShadow>[
            BoxShadow(
              color: primary.withValues(alpha: isMine ? 0.16 : 0.06),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,

          children: <Widget>[
            // ================================================================
            // TEXT
            // ================================================================
            Align(
              alignment: Alignment.centerLeft,

              child: Text(
                message.text,

                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: isMine ? Colors.white : incomingText,

                  fontSize: isWorker ? 12.4 : 13.4,
                  height: 1.4,

                  fontWeight: FontWeight.w500,
                ),
              ),
            ),

            const SizedBox(height: 5),

            // ================================================================
            // TIME + READ STATE
            // ================================================================
            Row(
              mainAxisSize: MainAxisSize.min,

              children: <Widget>[
                Text(
                  _formattedTime,

                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: isMine
                        ? Colors.white.withValues(alpha: 0.72)
                        : incomingMuted,

                    fontSize: isWorker ? 8.8 : 9.5,

                    fontWeight: FontWeight.w500,
                  ),
                ),

                if (isMine) ...<Widget>[
                  const SizedBox(width: 4),

                  Icon(
                    _readByOther ? Icons.done_all_rounded : Icons.done_rounded,

                    size: 14,

                    color: Colors.white.withValues(
                      alpha: _readByOther ? 0.95 : 0.68,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// MESSAGE COMPOSER
// ============================================================================

class _MessageComposer extends StatelessWidget {
  const _MessageComposer({
    required this.controller,
    required this.isSending,
    required this.isWorker,
    required this.onSend,
  });

  final TextEditingController controller;

  final bool isSending;
  final bool isWorker;

  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final textPrimary = isWorker
        ? AppColors.textPrimary
        : AppColors.customerTextPrimary;

    final textMuted = isWorker
        ? AppColors.textMuted
        : AppColors.customerTextMuted;

    return SafeArea(
      top: false,

      minimum: const EdgeInsets.fromLTRB(12, 4, 12, 9),

      child: ServlyGlassSurface(
        level: isWorker
            ? ServlyGlassLevel.liquid
            : ServlyGlassLevel.customerLiquid,

        radius: isWorker ? 27 : ServlyCustomerMetrics.liquidRadius,
        blur: isWorker ? 29 : ServlyCustomerMetrics.liquidBlur,

        padding: const EdgeInsets.fromLTRB(13, 7, 7, 7),

        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,

          children: <Widget>[
            // ================================================================
            // INPUT
            // ================================================================
            Expanded(
              child: TextField(
                controller: controller,

                enabled: !isSending,

                minLines: 1,
                maxLines: 4,

                maxLength: 1000,

                textCapitalization: TextCapitalization.sentences,

                keyboardType: TextInputType.multiline,

                textInputAction: TextInputAction.newline,

                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: textPrimary,
                  fontSize: isWorker ? 12.5 : 13.5,
                  height: 1.38,
                ),

                decoration: InputDecoration(
                  hintText: 'Message about this booking...',

                  counterText: '',

                  filled: false,

                  border: InputBorder.none,

                  enabledBorder: InputBorder.none,

                  focusedBorder: InputBorder.none,

                  disabledBorder: InputBorder.none,

                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 3,
                    vertical: 9,
                  ),

                  hintStyle: TextStyle(
                    color: textMuted.withValues(alpha: 0.86),
                    fontSize: isWorker ? 11.8 : 12.2,
                  ),
                ),
              ),
            ),

            const SizedBox(width: 7),

            // ================================================================
            // SEND
            // ================================================================
            _SendButton(
              isSending: isSending,
              isWorker: isWorker,
              onPressed: onSend,
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// SEND BUTTON
// ============================================================================

class _SendButton extends StatelessWidget {
  const _SendButton({
    required this.isSending,
    required this.isWorker,
    required this.onPressed,
  });

  final bool isSending;
  final bool isWorker;

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final muted = isWorker ? AppColors.textMuted : AppColors.customerTextMuted;

    return Material(
      color: Colors.transparent,

      child: InkWell(
        onTap: isSending ? null : onPressed,

        borderRadius: BorderRadius.circular(999),

        child: Ink(
          width: 46,
          height: 46,

          decoration: BoxDecoration(
            shape: BoxShape.circle,

            gradient: isSending
                ? LinearGradient(
                    colors: <Color>[
                      muted.withValues(alpha: 0.40),

                      muted.withValues(alpha: 0.25),
                    ],
                  )
                : isWorker
                ? AppGradients.primary
                : AppGradients.customerButton,

            border: Border.all(color: Colors.white.withValues(alpha: 0.78)),

            boxShadow: isSending
                ? null
                : isWorker
                ? AppShadows.blueGlow
                : AppShadows.customerGlow,
          ),

          child: Stack(
            alignment: Alignment.center,

            children: <Widget>[
              if (isSending)
                const ServlyProcessingPulse(
                  icon: Icons.send_rounded,
                  color: Colors.white,
                  size: 24,
                )
              else
                const Icon(Icons.send_rounded, color: Colors.white, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// LOADING
// ============================================================================

class _ChatLoading extends StatelessWidget {
  const _ChatLoading({required this.isWorker});

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    final secondary = isWorker
        ? AppColors.textSecondary
        : AppColors.customerTextSecondary;

    return Center(
      child: ServlyGlassSurface(
        level: isWorker
            ? ServlyGlassLevel.liquid
            : ServlyGlassLevel.customerLiquid,

        radius: 23,
        blur: 22,

        padding: const EdgeInsets.fromLTRB(24, 20, 24, 19),

        child: Column(
          mainAxisSize: MainAxisSize.min,

          children: <Widget>[
            const SizedBox(
              width: 220,
              child: Column(
                children: <Widget>[
                  ServlySkeletonBox(height: 13, radius: 7),
                  SizedBox(height: 8),
                  FractionallySizedBox(
                    widthFactor: 0.66,
                    child: ServlySkeletonBox(height: 10, radius: 5),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 11),

            Text(
              'Loading messages...',

              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: secondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// EMPTY CHAT
// ============================================================================

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.isWorker});

  final bool isWorker;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final primary = isWorker ? AppColors.primary : AppColors.customerPrimary;

    final primaryText = isWorker
        ? AppColors.textPrimary
        : AppColors.customerTextPrimary;

    final secondaryText = isWorker
        ? AppColors.textSecondary
        : AppColors.customerTextSecondary;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),

        child: Column(
          mainAxisSize: MainAxisSize.min,

          children: <Widget>[
            SizedBox(
              width: 82,
              height: 82,

              child: ServlyGlassSurface(
                level: isWorker
                    ? ServlyGlassLevel.liquid
                    : ServlyGlassLevel.customerLiquid,

                radius: 999,
                blur: 24,

                child: Center(
                  child: Icon(Icons.forum_outlined, size: 34, color: primary),
                ),
              ),
            ),

            const SizedBox(height: 17),

            Text(
              'Start the conversation',

              textAlign: TextAlign.center,

              style: theme.textTheme.titleLarge?.copyWith(
                color: primaryText,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),

            const SizedBox(height: 6),

            Text(
              isWorker
                  ? 'Use this chat for service details, directions and job updates.'
                  : 'Use this chat for service details, directions and booking updates.',

              textAlign: TextAlign.center,

              style: theme.textTheme.bodyMedium?.copyWith(
                color: secondaryText,
                fontSize: isWorker ? 11.5 : 12.5,
                height: 1.45,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ============================================================================
// FULL ERROR
// ============================================================================

class _ChatError extends StatelessWidget {
  const _ChatError({
    required this.isWorker,
    required this.message,
    required this.onRetry,
  });

  final bool isWorker;

  final String message;

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final primaryText = isWorker
        ? AppColors.textPrimary
        : AppColors.customerTextPrimary;

    final secondaryText = isWorker
        ? AppColors.textSecondary
        : AppColors.customerTextSecondary;

    final errorColor = Theme.of(context).colorScheme.error;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),

        child: ServlyGlassSurface(
          level: isWorker
              ? ServlyGlassLevel.liquid
              : ServlyGlassLevel.customerLiquid,

          radius: 24,
          blur: 22,

          padding: const EdgeInsets.fromLTRB(22, 21, 22, 18),

          child: Column(
            mainAxisSize: MainAxisSize.min,

            children: <Widget>[
              Container(
                width: 56,
                height: 56,

                decoration: BoxDecoration(
                  shape: BoxShape.circle,

                  color: errorColor.withValues(alpha: 0.08),
                ),

                child: Icon(
                  Icons.cloud_off_rounded,

                  size: 27,

                  color: errorColor,
                ),
              ),

              const SizedBox(height: 12),

              Text(
                'Unable to load chat',

                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: primaryText,
                  fontWeight: FontWeight.w800,
                ),
              ),

              const SizedBox(height: 6),

              Text(
                message,

                textAlign: TextAlign.center,

                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: secondaryText,
                  fontSize: isWorker ? 11 : 12,
                  height: 1.4,
                ),
              ),

              const SizedBox(height: 15),

              TextButton.icon(
                onPressed: onRetry,

                icon: const Icon(Icons.refresh_rounded),

                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// INLINE ERROR
// ============================================================================

class _InlineError extends StatelessWidget {
  const _InlineError({
    required this.isWorker,
    required this.message,
    required this.onRetry,
  });

  final bool isWorker;

  final String message;

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final secondary = isWorker
        ? AppColors.textSecondary
        : AppColors.customerTextSecondary;

    return ServlyGlassSurface(
      level: isWorker ? ServlyGlassLevel.card : ServlyGlassLevel.customerCard,

      radius: 17,
      blur: 14,
      animateBorder: false,

      padding: const EdgeInsets.fromLTRB(11, 8, 7, 8),

      child: Row(
        children: <Widget>[
          Icon(
            Icons.cloud_off_rounded,

            size: 18,

            color: Theme.of(context).colorScheme.error,
          ),

          const SizedBox(width: 8),

          Expanded(
            child: Text(
              message,

              maxLines: 2,

              overflow: TextOverflow.ellipsis,

              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: secondary,
                fontSize: isWorker ? 10 : 11,
              ),
            ),
          ),

          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
