import '../../../../core/constants/support_contact.dart';
import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';

class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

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
                        onTap: () {
                          Navigator.maybePop(context);
                        },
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
                        'Terms & Conditions',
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
                              Icons.gavel_outlined,
                              color: Colors.white,
                              size: 31,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'Using Servly responsibly',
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
                            'These Terms & Conditions govern access to and use of '
                            'Servly by customers and independent service providers.',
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
                            textAlign: TextAlign.center,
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
                    const _SectionTitle(title: 'Terms of use'),
                    const SizedBox(height: 9),

                    const _TermsSection(
                      number: '01',
                      icon: Icons.assignment_outlined,
                      title: 'Agreement & Operator',
                      description:
                          'Servly is operated by Hasnain Qureshi as an individual. '
                          'By creating an account, accessing the platform or using '
                          'Servly services after these terms are presented, you '
                          'agree to follow these Terms & Conditions and the Privacy '
                          'Policy. If you do not agree, do not use Servly.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '02',
                      icon: Icons.person_outline_rounded,
                      title: 'Eligibility & Minors',
                      description:
                          'You must have legal capacity to enter the relevant '
                          'transaction. A person who is legally a minor or otherwise '
                          'lacks capacity must not independently enter a binding '
                          'service transaction. A parent or legal guardian should '
                          'create, supervise or authorize the relevant account or '
                          'booking where required.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '03',
                      icon: Icons.account_circle_outlined,
                      title: 'Accounts & Security',
                      description:
                          'Provide accurate account information, keep your password '
                          'and authentication credentials confidential, and promptly '
                          'update information that becomes inaccurate. You are '
                          'responsible for activity carried out through your account '
                          'unless applicable law provides otherwise. Do not create '
                          'accounts for impersonation, fraud, abuse or unauthorized '
                          'access.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '04',
                      icon: Icons.home_repair_service_outlined,
                      title: 'Servly Marketplace',
                      description:
                          'Servly is a technology marketplace that helps customers '
                          'find and connect with independent workers or service '
                          'providers. Servly does not itself perform every listed '
                          'home service. A worker remains responsible for the '
                          'services that worker agrees to provide, subject to Servly '
                          'platform rules, verification requirements, safety '
                          'standards and applicable law.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '05',
                      icon: Icons.person_pin_circle_outlined,
                      title: 'Customer Responsibilities',
                      description:
                          'Customers must provide reasonably accurate service '
                          'details and location information, use the platform in good '
                          'faith, provide lawful access to the service location when '
                          'needed, avoid unsafe or illegal requests, treat workers '
                          'respectfully, and use booking, complaint and review tools '
                          'honestly.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '06',
                      icon: Icons.verified_user_outlined,
                      title: 'Worker Responsibilities & Verification',
                      description:
                          'Workers must provide truthful identity, profile, service '
                          'and experience information; complete required verification; '
                          'offer only services they are competent and legally able to '
                          'perform; keep required profile information current; follow '
                          'booking and safety rules; and perform accepted work with '
                          'reasonable care and professionalism. Verification reduces '
                          'risk but is not a guarantee of future conduct or service '
                          'quality.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '07',
                      icon: Icons.event_note_outlined,
                      title: 'Bookings, Offers & Service Agreement',
                      description:
                          'A customer booking request is not a guarantee that a '
                          'worker will be available. Where offers are supported, a '
                          'booking becomes assigned when a worker is selected or the '
                          'platform otherwise records acceptance. The customer and '
                          'selected worker are responsible for the service-specific '
                          'commitments they accept through Servly. Instant and '
                          'scheduled bookings remain subject to availability and the '
                          'booking state shown in the app.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '08',
                      icon: Icons.payments_outlined,
                      title: 'Prices, Payment & Taxes',
                      description:
                          'Any service price, rate, payment method or other monetary '
                          'term shown and accepted for a booking governs that booking '
                          'subject to applicable law. Servly may update future '
                          'platform pricing or payment features by giving appropriate '
                          'notice where required. Each user remains responsible for '
                          'taxes or legal obligations that apply to that user. These '
                          'terms do not create any wallet, top-up or commission rule '
                          'not separately implemented and disclosed by Servly.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '09',
                      icon: Icons.event_busy_outlined,
                      title: 'Cancellations, Availability & No-Show',
                      description:
                          'A booking may be cancelled only through cancellation '
                          'controls made available by Servly for the relevant user '
                          'and booking state. Users must not misuse booking requests, '
                          'accept work they do not reasonably intend to perform, or '
                          'use cancellation behavior to harass, manipulate or evade '
                          'platform rules. Any specific cancellation consequence must '
                          'be separately displayed or otherwise validly communicated.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '10',
                      icon: Icons.location_on_outlined,
                      title: 'Location, Arrival & Tracking',
                      description:
                          'Location features are provided to support booking '
                          'creation, worker discovery, destination handling and live '
                          'arrival tracking where enabled. Location information must '
                          'not be used to stalk, threaten, profile or misuse another '
                          'person. Tracking information is operational and may be '
                          'delayed, inaccurate or unavailable because of device, GPS, '
                          'network or service conditions.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '11',
                      icon: Icons.chat_bubble_outline_rounded,
                      title: 'Communication & Privacy',
                      description:
                          'Use Servly communication tools for legitimate '
                          'booking-related communication. Do not send unlawful, '
                          'threatening, abusive, deceptive, discriminatory, sexual, '
                          'spam or harmful content. Where Servly hides phone numbers '
                          'or restricts communication until a booking stage is '
                          'reached, users must not deliberately bypass those safety '
                          'controls. Personal information is handled under the '
                          'Servly Privacy Policy.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '12',
                      icon: Icons.star_outline_rounded,
                      title: 'Reviews, Complaints & Moderation',
                      description:
                          'Ratings, reviews and complaints must reflect genuine '
                          'experience and must not contain fabricated allegations, '
                          'harassment, unlawful content or manipulation. Servly may '
                          'investigate complaints, remove or restrict content, request '
                          'supporting information, preserve relevant records, and take '
                          'reasonable moderation or safety action.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '13',
                      icon: Icons.security_outlined,
                      title: 'Safety & Prohibited Conduct',
                      description:
                          'Do not use Servly for unlawful services, fraud, theft, '
                          'violence, threats, harassment, exploitation, impersonation, '
                          'unauthorized access, malicious software, manipulation of '
                          'bookings or reviews, collection or misuse of another '
                          'person\u2019s private information, or conduct that creates an '
                          'unreasonable safety or security risk. Users must comply '
                          'with applicable law and lawful platform safety directions.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '14',
                      icon: Icons.manage_accounts_outlined,
                      title: 'Warnings, Restrictions & Termination',
                      description:
                          'Servly may warn, restrict, suspend or terminate access '
                          'where reasonably necessary to enforce platform rules, '
                          'protect users, investigate suspected fraud or abuse, '
                          'respond to legal requirements, address security risk, or '
                          'protect platform integrity. Where appropriate, Servly may '
                          'consider context, severity, repetition and available '
                          'evidence. Account deletion remains governed by the Privacy '
                          'Policy and deletion process.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '15',
                      icon: Icons.copyright_outlined,
                      title: 'Platform & Intellectual Property',
                      description:
                          'Servly\u2019s software, branding, interface, design elements and '
                          'platform content are protected to the extent provided by '
                          'applicable law. Servly grants users a limited, revocable, '
                          'non-exclusive right to use the platform for its intended '
                          'purpose. Do not copy, reverse engineer, scrape, resell, '
                          'misrepresent or commercially exploit protected platform '
                          'elements except where permitted by law or written approval.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '16',
                      icon: Icons.cloud_outlined,
                      title: 'Platform Availability',
                      description:
                          'Servly may experience outages, maintenance, delayed '
                          'notifications, GPS inaccuracies, network failures or other '
                          'technical limitations. Servly does not guarantee that every '
                          'service request will receive an offer, that a worker will '
                          'always be available, or that the platform will operate '
                          'without interruption or error.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '17',
                      icon: Icons.balance_outlined,
                      title: 'Responsibility & Liability',
                      description:
                          'Nothing in these terms excludes or limits liability or '
                          'consumer rights that cannot lawfully be excluded. Subject '
                          'to applicable law, Servly is responsible for operating the '
                          'technology platform and its own acts or omissions, while '
                          'independent workers remain responsible for the services '
                          'they personally agree to provide. Servly is not a guarantor '
                          'of every worker\u2019s conduct, workmanship, availability or '
                          'fitness for a particular customer purpose.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '18',
                      icon: Icons.rule_folder_outlined,
                      title: 'Applicable Law & Disputes',
                      description:
                          'These Terms are governed by the laws of Pakistan, subject '
                          'to any mandatory consumer or other legal rights that apply. '
                          'The competent courts of Islamabad, Pakistan have '
                          'non-exclusive jurisdiction over disputes involving Servly '
                          'where they otherwise have jurisdiction under applicable '
                          'law. This does not prevent a customer, worker or other user '
                          'from using any court, consumer authority, tribunal or '
                          'remedy that applicable law makes available or mandatory. '
                          'Before formal proceedings, users may try to resolve a '
                          'matter through Servly\u2019s published support channels, but '
                          'doing so does not waive statutory rights or limitation '
                          'periods.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '19',
                      icon: Icons.update_outlined,
                      title: 'Changes to These Terms',
                      description:
                          'Servly may update these terms when platform features, '
                          'business rules or legal requirements change. The updated '
                          'version will show a revised date. Where required by '
                          'applicable law or where a change materially affects user '
                          'rights or obligations, Servly will provide appropriate '
                          'notice or obtain renewed agreement.',
                    ),
                    const SizedBox(height: 10),

                    const _TermsSection(
                      number: '20',
                      icon: Icons.contact_mail_outlined,
                      title: 'Contact',
                      description:
                          'Operator: Hasnain Qureshi. Office: Office 4, 3rd Floor, '
                          'Haq Nawaz Plaza, G-11 Markaz, Islamabad, Pakistan. '
                          'Servly\u2019s temporary support/legal/privacy contact is ${SupportContact.email}. '
                          'It must be replaced with the official contact before public launch.',
                    ),

                    const SizedBox(height: 18),

                    ServlyGlassSurface(
                      level: ServlyGlassLevel.customerLiquid,
                      radius: 23,
                      blur: 22,
                      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: AppColors.customerPrimary.withValues(
                                alpha: 0.08,
                              ),
                            ),
                            child: const Icon(
                              Icons.info_outline_rounded,
                              size: 20,
                              color: AppColors.customerPrimary,
                            ),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Text(
                                  'Launch items still pending',
                                  style: Theme.of(context).textTheme.titleSmall
                                      ?.copyWith(
                                        color: AppColors.customerTextPrimary,
                                        fontSize: 12.2,
                                        fontWeight: FontWeight.w800,
                                      ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Before public release, Servly must replace '
                                  '${SupportContact.email} with its official support/legal/privacy email. '
                                  'Pricing, wallet, commission, top-up or '
                                  'cancellation-penalty terms must be added only when '
                                  'those product rules are separately finalized and '
                                  'implemented.',
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(
                                        color: AppColors.customerTextSecondary,
                                        fontSize: 10,
                                        height: 1.42,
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

class _TermsSection extends StatelessWidget {
  const _TermsSection({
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
