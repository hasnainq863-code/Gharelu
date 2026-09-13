import '../../../../core/constants/support_contact.dart';
import 'package:flutter/material.dart';

import '../../../../core/design_system/design_system.dart';
import '../../../../shared/widgets/surfaces/servly_background.dart';
import '../../../../shared/widgets/surfaces/servly_glass_surface.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const String _lastUpdated = '20 August 2026';
  static const String _operator = 'Hasnain Qureshi';
  static const String _businessAddress =
      'Office 4, 3rd Floor, Haq Nawaz Plaza, G-11 Markaz, Islamabad, Pakistan';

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
                        'Privacy Policy',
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
                              Icons.privacy_tip_outlined,
                              color: Colors.white,
                              size: 31,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            'Your privacy matters',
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
                            'This Privacy Policy explains how Servly collects, '
                            'uses, shares, protects and retains information when '
                            'you use the Servly marketplace.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: AppColors.customerTextSecondary,
                                  fontSize: 11,
                                  height: 1.45,
                                ),
                          ),
                          const SizedBox(height: 10),
                          _MetaPill(
                            icon: Icons.event_outlined,
                            text: 'Last updated: $_lastUpdated',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    const _SectionTitle(title: 'Privacy Policy'),
                    const SizedBox(height: 9),

                    const _PolicySection(
                      number: '01',
                      icon: Icons.storefront_outlined,
                      title: 'About Servly & Scope',
                      description:
                          'Servly is operated by Hasnain Qureshi as an individual. '
                          'Servly is a technology marketplace that connects customers '
                          'seeking home services with independent service providers. '
                          'This policy applies to the Servly mobile application and '
                          'related platform services.',
                    ),
                    const SizedBox(height: 10),

                    const _PolicySection(
                      number: '02',
                      icon: Icons.person_outline_rounded,
                      title: 'Account & Profile Information',
                      description:
                          'We may collect information you provide or generate when '
                          'creating and using an account, including your name, phone '
                          'number, email address if provided, account role, profile '
                          'photo, address or city information, account and verification '
                          'status, service preferences, and account creation or update '
                          'timestamps. Authentication and session information is used '
                          'to sign you in and protect your account.',
                    ),
                    const SizedBox(height: 10),

                    const _PolicySection(
                      number: '03',
                      icon: Icons.receipt_long_outlined,
                      title: 'Bookings & Service Information',
                      description:
                          'When you request or provide a service, Servly may process '
                          'the service category, booking type, problem description, '
                          'photo attachments or references you choose to provide where supported, '
                          'booking address, landmark, coordinates, worker offers, '
                          'selected worker, booking status, lifecycle timestamps, '
                          'service history and related operational records. This '
                          'information is used to create, match, manage, complete and '
                          'support bookings.',
                    ),
                    const SizedBox(height: 10),

                    const _PolicySection(
                      number: '04',
                      icon: Icons.location_on_outlined,
                      title: 'Location, Discovery & Live Tracking',
                      description:
                          'Customer location may be used to create a booking, identify '
                          'the service destination and find suitable nearby workers. '
                          'When an available worker participates in discovery, Servly '
                          'uses a coarser worker location for nearby-worker matching. '
                          'After a booking is accepted and tracking is active, Servly '
                          'may process the worker’s more precise location and related '
                          'movement data such as heading, speed, accuracy and update '
                          'time so the customer can follow arrival progress. Location '
                          'access is used for these service functions, not for selling '
                          'location data.',
                    ),
                    const SizedBox(height: 10),

                    const _PolicySection(
                      number: '05',
                      icon: Icons.verified_user_outlined,
                      title: 'Worker Verification',
                      description:
                          'Workers may be required to provide a profile photo, service '
                          'information, experience details, a clear CNIC image and a '
                          'verification selfie holding the CNIC. CNIC and verification '
                          'selfie material is used for identity and worker-verification '
                          'purposes. These private verification documents are not shown '
                          'publicly to customers. Access is restricted to the worker, '
                          'authorized Servly administrators and systems that need the '
                          'information for verification, safety or account handling.',
                    ),
                    const SizedBox(height: 10),

                    const _PolicySection(
                      number: '06',
                      icon: Icons.forum_outlined,
                      title: 'Messages, Reviews, Complaints & Notifications',
                      description:
                          'Servly may process in-app booking messages, reviews, ratings, '
                          'complaints, support information and moderation or safety '
                          'records. We also process notification preferences, device '
                          'push-notification tokens and notification delivery records '
                          'to send booking, offer, arrival, completion, cancellation '
                          'and chat updates. Communications may be reviewed or retained '
                          'when reasonably necessary for support, abuse prevention, '
                          'dispute handling, safety or legal obligations.',
                    ),
                    const SizedBox(height: 10),

                    const _PolicySection(
                      number: '07',
                      icon: Icons.analytics_outlined,
                      title: 'Technical & Analytics Information',
                      description:
                          'Servly may process technical information needed to operate '
                          'and secure the app, including device or app identifiers, '
                          'authentication events, network or error information and '
                          'analytics events where analytics is enabled. We use this '
                          'information to maintain reliability, diagnose problems, '
                          'protect the platform and understand feature performance. '
                          'Servly does not sell personal or sensitive user data.',
                    ),
                    const SizedBox(height: 10),

                    const _PolicySection(
                      number: '08',
                      icon: Icons.cloud_outlined,
                      title: 'Technology & Service Providers',
                      description:
                          'Servly uses third-party infrastructure and technology '
                          'providers to operate the platform. Current app components '
                          'include Google/Firebase services for authentication, data '
                          'storage, messaging and analytics; Supabase for '
                          'authentication, file storage, and location/tracking-related services; and '
                          'mapping, geolocation or geocoding technologies used by '
                          'booking and tracking features. These providers may process '
                          'information on Servly’s behalf according to their services '
                          'and applicable terms.',
                    ),
                    const SizedBox(height: 10),

                    const _PolicySection(
                      number: '09',
                      icon: Icons.share_outlined,
                      title: 'When Information Is Shared',
                      description:
                          'Information is shared only as reasonably necessary to '
                          'operate the marketplace, complete a booking, provide a '
                          'requested feature, protect users, administer the platform or '
                          'meet legal obligations. Customers and workers may receive '
                          'booking information needed for an accepted service. Worker '
                          'public profile information may be shown to customers. '
                          'Precise live worker location is limited to the active '
                          'accepted-booking tracking context. Authorized administrators '
                          'and technology providers may access information only for '
                          'their relevant operational functions. We may also disclose '
                          'information when required by applicable law, valid legal '
                          'process, or to address fraud, abuse or safety risks.',
                    ),
                    const SizedBox(height: 10),

                    const _PolicySection(
                      number: '10',
                      icon: Icons.security_rounded,
                      title: 'Security',
                      description:
                          'Servly uses technical and access-control measures designed '
                          'to protect personal information. Private worker-verification '
                          'documents are separated from public worker-profile data, and '
                          'tracking access is restricted to authorized booking '
                          'participants and active service contexts. Data is transmitted '
                          'through secured service connections where supported. No '
                          'internet or storage system can be guaranteed completely '
                          'secure, so Servly cannot promise absolute security.',
                    ),
                    const SizedBox(height: 10),

                    const _PolicySection(
                      number: '11',
                      icon: Icons.delete_outline_rounded,
                      title: 'Retention & Account Deletion',
                      description:
                          'Servly keeps information only for as long as reasonably '
                          'needed for platform operation, safety, dispute handling, '
                          'fraud prevention, record integrity and applicable legal '
                          'requirements. A user may request account deletion from '
                          'Servly’s account settings after the required identity or '
                          'password reauthentication. An active booking or active job '
                          'must be completed or otherwise cleared before deletion can '
                          'be processed. When deletion is processed, Servly removes the '
                          'user’s Firebase and Supabase authentication identities, '
                          'registered device records, private worker-verification '
                          'records, worker public-profile data and stored worker profile, '
                          'CNIC and verification-selfie images, and anonymizes direct '
                          'profile fields. Servly also deletes chat messages and reviews '
                          'authored by the departing user, removes notifications addressed '
                          'to that account, and removes or anonymizes the departing '
                          'user’s identifiers from retained notification records. '
                          'Historical booking records may be retained in minimized form: '
                          'customer name, problem description, photo references, exact '
                          'coordinates, address and landmark are removed for a departing '
                          'customer, while cached worker identity/profile information is '
                          'anonymized for a departing worker. Internal participant IDs, '
                          'booking/service/status records, a minimal deletion-processing '
                          'record, complaints and administrative audit records may be '
                          'retained where reasonably necessary for disputes, safety, '
                          'fraud prevention, accountability, record integrity or '
                          'applicable legal obligations.',
                    ),
                    const SizedBox(height: 10),

                    const _PolicySection(
                      number: '12',
                      icon: Icons.tune_rounded,
                      title: 'Your Choices',
                      description:
                          'You may update available profile information, control '
                          'notification preferences, decide whether to provide optional '
                          'booking descriptions or photos, manage device permissions '
                          'through your device settings, and request account deletion. '
                          'Disabling a permission such as location or camera access may '
                          'prevent the feature that depends on that permission from '
                          'working correctly. For development builds, privacy contact is temporarily '
                          'set to ${SupportContact.email}. This placeholder must be '
                          'replaced before public release.',
                    ),
                    const SizedBox(height: 10),

                    const _PolicySection(
                      number: '13',
                      icon: Icons.family_restroom_outlined,
                      title: 'Minors & Guardian Responsibility',
                      description:
                          'Servly may be used in connection with household services '
                          'that benefit people of any age. A person who is legally a '
                          'minor or otherwise lacks capacity to enter a binding service '
                          'transaction must not independently enter that transaction. '
                          'A parent or legal guardian should create, supervise or '
                          'authorize the relevant account or booking where required.',
                    ),
                    const SizedBox(height: 10),

                    const _PolicySection(
                      number: '14',
                      icon: Icons.public_outlined,
                      title: 'Processing Across Service Locations',
                      description:
                          'Servly relies on cloud and technology providers whose '
                          'systems may process or store information in locations outside '
                          'Pakistan. Where information is handled through those '
                          'providers, Servly expects it to be used for the relevant '
                          'service functions and protected through appropriate technical '
                          'and contractual safeguards available for those services.',
                    ),
                    const SizedBox(height: 10),

                    const _PolicySection(
                      number: '15',
                      icon: Icons.update_rounded,
                      title: 'Changes to This Policy',
                      description:
                          'Servly may update this Privacy Policy when platform features, '
                          'data practices, service providers or legal requirements '
                          'change. The updated policy will show a revised “Last updated” '
                          'date. Where a change materially affects how personal '
                          'information is handled, Servly may provide additional notice '
                          'through the app or another appropriate channel.',
                    ),

                    const SizedBox(height: 18),
                    _ContactCard(
                      operator: _operator,
                      address: _businessAddress,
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

class _PolicySection extends StatelessWidget {
  const _PolicySection({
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
                    height: 1.48,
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

class _MetaPill extends StatelessWidget {
  const _MetaPill({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: Colors.white.withValues(alpha: 0.42),
        border: Border.all(color: Colors.white.withValues(alpha: 0.64)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(icon, size: 14, color: AppColors.customerPrimary),
          const SizedBox(width: 6),
          Text(
            text,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactCard extends StatelessWidget {
  const _ContactCard({required this.operator, required this.address});

  final String operator;
  final String address;

  @override
  Widget build(BuildContext context) {
    return ServlyGlassSurface(
      level: ServlyGlassLevel.customerLiquid,
      radius: 22,
      blur: 21,
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.customerPrimary.withValues(alpha: 0.08),
                ),
                child: const Icon(
                  Icons.contact_support_outlined,
                  color: AppColors.customerPrimary,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Privacy contact',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: AppColors.customerTextPrimary,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Operator: $operator',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 10,
              height: 1.45,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Address: $address',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 10,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            'Privacy email: ${SupportContact.email} (temporary placeholder).',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: AppColors.customerTextSecondary,
              fontSize: 10,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
