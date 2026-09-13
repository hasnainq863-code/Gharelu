import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';

class CommunityStandardsScreen extends StatelessWidget {
  const CommunityStandardsScreen({super.key});

  static const String _lastUpdated = '20 August 2026';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.customerBackground,
      body: ServlyBackground(
        customerStyle: true,
        child: SafeArea(
          child: Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: Row(
                  children: <Widget>[
                    SizedBox(
                      width: 45,
                      height: 45,
                      child: ServlyGlassSurface(
                        level: ServlyGlassLevel.customerLiquid,
                        radius: 999,
                        blur: 18,
                        animateBorder: false,
                        padding: EdgeInsets.zero,
                        onTap: () => Navigator.maybePop(context),
                        child: const Center(
                          child: Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 18,
                            color: AppColors.customerTextPrimary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'Safety & Community Standards',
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
              Expanded(
                child: ListView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 34),
                  children: <Widget>[
                    ServlyGlassSurface(
                      level: ServlyGlassLevel.customerLiquid,
                      radius: 27,
                      blur: 27,
                      padding: const EdgeInsets.fromLTRB(19, 21, 19, 20),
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
                              Icons.shield_outlined,
                              color: Colors.white,
                              size: 31,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'Safety applies to everyone',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(
                                  color: AppColors.customerTextPrimary,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            'These standards explain the conduct expected from '
                            'customers and workers when using Servly, communicating '
                            'through the platform, and carrying out a booking.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: AppColors.customerTextSecondary,
                                  fontSize: 11,
                                  height: 1.45,
                                ),
                          ),
                          const SizedBox(height: 9),
                          Text(
                            'Last updated: $_lastUpdated',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: AppColors.customerTextMuted,
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    const _SectionTitle(title: 'Community standards'),
                    const SizedBox(height: 9),

                    const _StandardsSection(
                      number: '01',
                      icon: Icons.handshake_outlined,
                      title: 'Respect & Fair Treatment',
                      description:
                          'Treat other users respectfully. Harassment, threats, '
                          'intimidation, bullying, stalking, sexual harassment, '
                          'hateful conduct, discriminatory abuse, coercion and '
                          'retaliation are not permitted. Disagreements about a '
                          'booking must be handled without threats or abuse.',
                    ),
                    const SizedBox(height: 10),

                    const _StandardsSection(
                      number: '02',
                      icon: Icons.person_search_outlined,
                      title: 'Identity & Honest Information',
                      description:
                          'Do not impersonate another person, falsify identity or '
                          'verification information, use another person’s account, '
                          'submit misleading service credentials, or knowingly give '
                          'false booking information. Worker verification reduces '
                          'risk but is not a guarantee of future conduct or quality.',
                    ),
                    const SizedBox(height: 10),

                    const _StandardsSection(
                      number: '03',
                      icon: Icons.home_outlined,
                      title: 'Safe Service Requests',
                      description:
                          'Customers must not request unlawful, violent, exploitative '
                          'or clearly unsafe work through Servly. Provide reasonably '
                          'accurate information about the requested task and known '
                          'conditions that could materially affect safe performance. '
                          'Do not pressure a worker to perform work outside the '
                          'accepted service or beyond what the worker can safely do.',
                    ),
                    const SizedBox(height: 10),

                    const _StandardsSection(
                      number: '04',
                      icon: Icons.home_repair_service_outlined,
                      title: 'Safe & Professional Service',
                      description:
                          'Workers must offer only services they are competent and '
                          'legally able to perform, follow reasonable safety '
                          'practices, respect the customer’s property and privacy, '
                          'and avoid conduct that creates an unreasonable risk to '
                          'people, property or the service location. A worker should '
                          'not continue work that cannot reasonably be performed '
                          'safely.',
                    ),
                    const SizedBox(height: 10),

                    const _StandardsSection(
                      number: '05',
                      icon: Icons.lock_person_outlined,
                      title: 'Privacy & Personal Boundaries',
                      description:
                          'Use personal, location and booking information only for '
                          'legitimate Servly purposes. Do not stalk, monitor, publish, '
                          'sell, misuse or retain another user’s private information '
                          'for an unrelated purpose. Do not photograph, record or '
                          'share private areas, documents or people without a lawful '
                          'and appropriate reason and any consent required by law.',
                    ),
                    const SizedBox(height: 10),

                    const _StandardsSection(
                      number: '06',
                      icon: Icons.chat_bubble_outline_rounded,
                      title: 'Communication',
                      description:
                          'Keep booking communication relevant and respectful. '
                          'Threatening, abusive, deceptive, sexually explicit, spam '
                          'or malicious messages are prohibited. Do not deliberately '
                          'bypass Servly controls that hide phone numbers or restrict '
                          'communication to a booking stage.',
                    ),
                    const SizedBox(height: 10),

                    const _StandardsSection(
                      number: '07',
                      icon: Icons.location_on_outlined,
                      title: 'Location & Tracking',
                      description:
                          'Location and live-tracking features may be used only for '
                          'legitimate booking, worker-discovery, arrival and service '
                          'coordination purposes. Do not use location information to '
                          'stalk, threaten, follow or profile another person outside '
                          'the legitimate booking context.',
                    ),
                    const SizedBox(height: 10),

                    const _StandardsSection(
                      number: '08',
                      icon: Icons.star_outline_rounded,
                      title: 'Reviews & Complaints',
                      description:
                          'Reviews, ratings and complaints must relate to genuine '
                          'experience. Do not fabricate incidents, coordinate fake '
                          'reviews, pressure another user for a particular rating, '
                          'trade benefits for reviews, or use complaints to harass or '
                          'retaliate. Servly may preserve relevant records while a '
                          'complaint or safety issue is reviewed.',
                    ),
                    const SizedBox(height: 10),

                    const _StandardsSection(
                      number: '09',
                      icon: Icons.no_accounts_outlined,
                      title: 'Fraud & Platform Abuse',
                      description:
                          'Fraud, theft, scams, account abuse, manipulation of '
                          'bookings or offers, unauthorized access, malicious '
                          'software, deliberate interference with Servly systems, '
                          'evasion of account restrictions, and misuse of platform '
                          'features are prohibited.',
                    ),
                    const SizedBox(height: 10),

                    const _StandardsSection(
                      number: '10',
                      icon: Icons.warning_amber_rounded,
                      title: 'Unsafe or Emergency Situations',
                      description:
                          'Servly is not an emergency-response service. If a situation '
                          'creates immediate danger, prioritize personal safety, move '
                          'away from the danger when reasonably possible, and contact '
                          'the appropriate local emergency service or authority. '
                          'Servly support and complaint tools may be used afterward '
                          'for platform-related reporting where available.',
                    ),
                    const SizedBox(height: 10),

                    const _StandardsSection(
                      number: '11',
                      icon: Icons.report_outlined,
                      title: 'Reporting Concerns',
                      description:
                          'Use Servly’s available complaint, booking-history or '
                          'support tools to report suspected abuse, fraud, serious '
                          'misconduct or safety concerns. Provide truthful information '
                          'and relevant evidence where available. Do not make reports '
                          'you know to be false.',
                    ),
                    const SizedBox(height: 10),

                    const _StandardsSection(
                      number: '12',
                      icon: Icons.admin_panel_settings_outlined,
                      title: 'Review & Enforcement',
                      description:
                          'Servly may review relevant account, booking, message, '
                          'complaint, verification and safety records where reasonably '
                          'necessary to investigate a report or protect the platform. '
                          'Depending on context, severity, repetition and available '
                          'evidence, Servly may warn, restrict, suspend or terminate '
                          'access, remove content, or take other reasonable action '
                          'consistent with the Terms & Conditions and applicable law.',
                    ),
                    const SizedBox(height: 10),

                    const _StandardsSection(
                      number: '13',
                      icon: Icons.rule_outlined,
                      title: 'Relationship to Other Servly Policies',
                      description:
                          'These standards supplement the Servly Terms & Conditions '
                          'and Privacy Policy. If these standards conflict with '
                          'mandatory applicable law, that law controls. Account '
                          'deletion and personal-data handling remain governed by the '
                          'Privacy Policy and Servly’s deletion process.',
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

class _StandardsSection extends StatelessWidget {
  const _StandardsSection({
    required this.number,
    required this.icon,
    required this.title,
    required this.description,
  });

  final String number;
  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerCard,
      radius: 21,
      blur: 17,
      animateBorder: false,
      padding: const EdgeInsets.fromLTRB(13, 12, 13, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          SizedBox(
            width: 43,
            height: 43,
            child: ServlyGlassSurface(
              level: ServlyGlassLevel.customerLiquid,
              radius: 14,
              blur: 13,
              animateBorder: false,
              padding: EdgeInsets.zero,
              child: Center(
                child: Icon(icon, color: AppColors.customerPrimary, size: 19),
              ),
            ),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppColors.customerTextPrimary,
                          fontSize: 11.8,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    Text(
                      number,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: AppColors.customerTextMuted,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.customerTextSecondary,
                    fontSize: 9.8,
                    height: 1.42,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
