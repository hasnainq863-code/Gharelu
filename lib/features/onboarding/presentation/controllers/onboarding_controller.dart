import 'package:shared_preferences/shared_preferences.dart';

import '../models/onboarding_page_model.dart';

class OnboardingController {
  OnboardingController._();

  static const String completedPreferenceKey = 'servly_onboarding_completed';

  static Future<bool> isCompleted() async {
    final preferences = await SharedPreferences.getInstance();

    return preferences.getBool(completedPreferenceKey) ?? false;
  }

  static Future<void> markCompleted() async {
    final preferences = await SharedPreferences.getInstance();

    await preferences.setBool(completedPreferenceKey, true);
  }

  static const List<OnboardingPageModel> pages = [
    OnboardingPageModel(
      image: 'assets/images/onboarding/onboarding1.png',
      title: 'Find Trusted Services Easily',
      description:
          'Connect with verified professionals for all your home service needs.',
    ),
    OnboardingPageModel(
      image: 'assets/images/onboarding/onboarding2.png',
      title: 'Book Services With Confidence',
      description:
          'Choose your worker, schedule your service, and get the job done.',
    ),
  ];
}
