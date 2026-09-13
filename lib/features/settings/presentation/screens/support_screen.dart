import '../../../../core/constants/support_contact.dart';
import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key});

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  int? _expandedQuestion;

  static const List<_SupportQuestion> _questions = <_SupportQuestion>[
    _SupportQuestion(
      icon: Icons.home_repair_service_outlined,
      title: 'How do I book a service?',
      answer:
          'Choose a service from the Customer Home screen, select Instant or Scheduled booking, add the booking details and confirm your location. Servly will then search for available workers.',
    ),
    _SupportQuestion(
      icon: Icons.person_search_outlined,
      title: 'How are workers selected?',
      answer:
          'Available workers can send offers for your booking. You can review the worker information and price shown by Servly before selecting an offer.',
    ),
    _SupportQuestion(
      icon: Icons.location_on_outlined,
      title: 'How does live tracking work?',
      answer:
          'After a worker is selected and starts travelling to your service location, the tracking screen can show the worker location and booking progress.',
    ),
    _SupportQuestion(
      icon: Icons.chat_bubble_outline_rounded,
      title: 'When can I chat with a worker?',
      answer:
          'Booking chat becomes available after a worker has been selected. For safety, keep booking communication inside Servly and avoid sharing personal phone numbers.',
    ),
    _SupportQuestion(
      icon: Icons.history_rounded,
      title: 'Where can I see old bookings?',
      answer:
          'Open Profile & Settings and select Booking History. Completed and closed bookings are stored there along with available review and complaint information.',
    ),
    _SupportQuestion(
      icon: Icons.star_outline_rounded,
      title: 'How do reviews work?',
      answer:
          'After an eligible completed booking, you can leave a rating and optional comment from your booking history.',
    ),
    _SupportQuestion(
      icon: Icons.report_problem_outlined,
      title: 'How do I report a booking issue?',
      answer:
          'Open the relevant booking in Booking History and use the available report or complaint option. Provide truthful and specific information about what happened. Submitted complaints can also show their current status.',
    ),
    _SupportQuestion(
      icon: Icons.rule_folder_outlined,
      title: 'What happens after I submit a complaint?',
      answer:
          'A submitted complaint can be reviewed by authorized Servly administrators. Its status can include open, reviewing, resolved or rejected. A complaint status describes the platform review state and does not by itself promise compensation, a refund, a legal outcome or a response time.',
    ),
    _SupportQuestion(
      icon: Icons.health_and_safety_outlined,
      title: 'What should I do if I feel unsafe?',
      answer:
          'Servly is not an emergency-response service. If there is immediate danger, prioritize your personal safety and contact the appropriate local emergency service or authority. Use Servly complaint or support tools afterward where appropriate for the platform-related issue.',
    ),
    _SupportQuestion(
      icon: Icons.lock_outline_rounded,
      title: 'How do I change my password?',
      answer:
          'Open Profile & Settings and choose Change Password. Servly verifies the phone number connected to your account before allowing you to create a new password.',
    ),
  ];

  void _toggleQuestion(int index) {
    setState(() {
      _expandedQuestion = _expandedQuestion == index ? null : index;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.customerBackground,

      body: ServlyBackground(
        customerStyle: true,

        child: SafeArea(
          child: Column(
            children: <Widget>[
              // ==============================================================
              // HEADER
              // ==============================================================
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Row(
                  children: <Widget>[
                    ServlyGlassIconButton(
                      icon: Icons.arrow_back_ios_new_rounded,
                      customerStyle: true,
                      size: 45,
                      tooltip: 'Go back',
                      onPressed: () {
                        Navigator.maybePop(context);
                      },
                    ),

                    const SizedBox(width: 14),

                    Expanded(
                      child: Text(
                        'Help & Support',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: AppColors.customerTextPrimary,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.45,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // ==============================================================
              // CONTENT
              // ==============================================================
              Expanded(
                child: ListView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 34),
                  children: <Widget>[
                    // ========================================================
                    // HERO
                    // ========================================================
                    ServlyGlassSurface(
                      level: ServlyGlassLevel.customerLiquid,
                      radius: 27,
                      blur: 27,
                      padding: const EdgeInsets.fromLTRB(18, 20, 18, 19),
                      child: Column(
                        children: <Widget>[
                          Container(
                            width: 70,
                            height: 70,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: AppGradients.customerButton,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.78),
                              ),
                              boxShadow: AppShadows.customerGlow,
                            ),
                            child: const Icon(
                              Icons.support_agent_rounded,
                              color: Colors.white,
                              size: 31,
                            ),
                          ),

                          const SizedBox(height: 14),

                          Text(
                            'How can we help?',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(
                                  color: AppColors.customerTextPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                ),
                          ),

                          const SizedBox(height: 6),

                          Text(
                            'Find quick answers about bookings, workers, tracking, chat and your Servly account.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: AppColors.customerTextSecondary,
                                  fontSize: 11,
                                  height: 1.45,
                                ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 18),

                    // ========================================================
                    // QUICK HELP
                    // ========================================================
                    const _SectionTitle(title: 'Quick help'),

                    const SizedBox(height: 8),

                    Row(
                      children: const <Widget>[
                        Expanded(
                          child: _QuickHelpCard(
                            icon: Icons.receipt_long_outlined,
                            title: 'Bookings',
                            subtitle: 'Booking & history',
                          ),
                        ),

                        SizedBox(width: 10),

                        Expanded(
                          child: _QuickHelpCard(
                            icon: Icons.location_on_outlined,
                            title: 'Tracking',
                            subtitle: 'Worker location',
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 10),

                    Row(
                      children: const <Widget>[
                        Expanded(
                          child: _QuickHelpCard(
                            icon: Icons.chat_bubble_outline_rounded,
                            title: 'Chat',
                            subtitle: 'Safe messaging',
                          ),
                        ),

                        SizedBox(width: 10),

                        Expanded(
                          child: _QuickHelpCard(
                            icon: Icons.person_outline_rounded,
                            title: 'Account',
                            subtitle: 'Profile & security',
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 19),

                    // ========================================================
                    // FAQ
                    // ========================================================
                    const _SectionTitle(title: 'Frequently asked questions'),

                    const SizedBox(height: 8),

                    ...List<Widget>.generate(_questions.length, (index) {
                      final question = _questions[index];

                      final expanded = _expandedQuestion == index;

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 9),
                        child: _QuestionCard(
                          question: question,
                          expanded: expanded,
                          onTap: () {
                            _toggleQuestion(index);
                          },
                        ),
                      );
                    }),

                    const SizedBox(height: 8),

                    // ========================================================
                    // DIRECT SUPPORT
                    // ========================================================
                    const _SectionTitle(title: 'Need more help?'),

                    const SizedBox(height: 8),

                    ServlyGlassSurface(
                      level: ServlyGlassLevel.customerLiquid,
                      radius: 23,
                      blur: 22,
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.customerPrimary.withValues(
                                alpha: 0.08,
                              ),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.72),
                              ),
                            ),
                            child: const Icon(
                              Icons.headset_mic_outlined,
                              size: 21,
                              color: AppColors.customerPrimary,
                            ),
                          ),

                          const SizedBox(width: 11),

                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'Direct Servly Support',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        color: AppColors.customerTextPrimary,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                ),

                                const SizedBox(height: 4),

                                Text(
                                  'Servly\u2019s temporary support/legal/privacy contact is ${SupportContact.email}. This development placeholder must be replaced before public launch. Until then, use the available in-app booking, Booking History and complaint tools for platform-related issues.',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: AppColors.customerTextSecondary,
                                        fontSize: 10,
                                        height: 1.4,
                                      ),
                                ),

                                const SizedBox(height: 8),

                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(999),
                                    color: AppColors.customerPrimary.withValues(
                                      alpha: 0.07,
                                    ),
                                  ),
                                  child: const Text(
                                    'Temporary contact',
                                    style: TextStyle(
                                      color: AppColors.customerPrimary,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // ========================================================
                    // SAFETY NOTE
                    // ========================================================
                    ServlyGlassSurface(
                      level: ServlyGlassLevel.customerCard,
                      radius: 20,
                      blur: 16,
                      animateBorder: false,
                      padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.customerPrimary.withValues(
                                alpha: 0.08,
                              ),
                            ),
                            child: const Icon(
                              Icons.shield_outlined,
                              size: 18,
                              color: AppColors.customerPrimary,
                            ),
                          ),

                          const SizedBox(width: 10),

                          Expanded(
                            child: Text(
                              "For booking safety, keep worker communication inside Servly, avoid sharing personal phone numbers, and use the booking complaint option when you need to report an issue. See Safety & Community Standards for conduct rules. Account deletion is handled through Servly's separate deletion process and is covered by the Privacy Policy. Other personal-data handling is also covered by the Privacy Policy, while platform-use rules are covered by the Terms & Conditions.",
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: AppColors.customerTextSecondary,
                                    fontSize: 10,
                                    height: 1.42,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// SUPPORT DATA
// ============================================================================

class _SupportQuestion {
  const _SupportQuestion({
    required this.icon,
    required this.title,
    required this.answer,
  });

  final IconData icon;
  final String title;
  final String answer;
}

// ============================================================================
// SECTION TITLE
// ============================================================================

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
          color: AppColors.customerTextPrimary,
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

// ============================================================================
// QUICK HELP CARD
// ============================================================================

class _QuickHelpCard extends StatelessWidget {
  const _QuickHelpCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 20,
      blur: 16,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(12, 13, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.customerPrimary.withValues(alpha: 0.08),
            ),
            child: Icon(icon, size: 18, color: AppColors.customerPrimary),
          ),

          const SizedBox(height: 10),

          Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: AppColors.customerTextPrimary,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
          ),

          const SizedBox(height: 2),

          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 9,
            ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// FAQ CARD
// ============================================================================

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.question,
    required this.expanded,
    required this.onTap,
  });

  final _SupportQuestion question;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: expanded
          ? ServlyGlassLevel.customerLiquid
          : ServlyGlassLevel.customerCard,
      radius: 20,
      blur: expanded ? 21 : 16,
      animateBorder: expanded,
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(13, 11, 11, 11),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 37,
                height: 37,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.customerPrimary.withValues(alpha: 0.08),
                ),
                child: Icon(
                  question.icon,
                  size: 18,
                  color: AppColors.customerPrimary,
                ),
              ),

              const SizedBox(width: 10),

              Expanded(
                child: Text(
                  question.title,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 11.5,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),

              const SizedBox(width: 8),

              AnimatedRotation(
                turns: expanded ? 0.5 : 0,
                duration: const Duration(milliseconds: 200),
                child: const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: AppColors.customerTextMuted,
                  size: 21,
                ),
              ),
            ],
          ),

          AnimatedCrossFade(
            duration: const Duration(milliseconds: 200),
            crossFadeState: expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(47, 9, 6, 3),
              child: Text(
                question.answer,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.customerTextSecondary,
                  fontSize: 10,
                  height: 1.45,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
