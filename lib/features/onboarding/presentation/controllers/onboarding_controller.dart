import '../models/onboarding_page_model.dart';

class OnboardingController {
  OnboardingController._();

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
