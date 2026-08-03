# Implementation Plan - Servly Account & Booking Lifecycle Enhancements

Fix and extend the existing Servly application lifecycle across 6 phased problems without altering folder structure, moving existing files, or replacing existing Firebase / GetIt / ChangeNotifier / Supabase architecture.

## User Review Required

> [!IMPORTANT]
> **Authentication Security Preservation**: Firebase Phone Authentication will be preserved as the primary authentication mechanism. Returning user session gate will read valid Firebase auth state and Firestore user profiles on app startup (Splash) and post-OTP verification.
> **Live Location Tracking Integration**: Supabase Realtime tracking will automatically trigger when worker presses "Start Journey" on the new `WorkerActiveJobScreen` and stop when booking completes or is cancelled.

## Open Questions

None at this time. All business requirements, lifecycle states, and safety constraints are clear.

---

## Proposed Changes

### Core Routes & App Router

#### [MODIFY] [app_routes.dart](file:///f:/servly/lib/core/routes/app_routes.dart)
- Add constants for new screens: `static const String workerProfileSetup = '/worker-profile-setup';` and `static const String workerActiveJob = '/worker-active-job';`.

#### [MODIFY] [app_router.dart](file:///f:/servly/lib/app/app_router.dart)
- Add route definitions for `AppRoutes.workerProfileSetup` and `AppRoutes.workerActiveJob`.

---

### Authentication, User Models & Startup Gate

#### [MODIFY] [auth_user.dart](file:///f:/servly/lib/features/auth/domain/entities/auth_user.dart)
#### [MODIFY] [auth_user_model.dart](file:///f:/servly/lib/features/auth/data/models/auth_user_model.dart)
- Add optional fields: `verificationStatus` ('pending' | 'approved' | 'rejected'), `workerProfileComplete` (bool), `servicesProvided` (List<String>), `yearsExperience` (int), `experienceDescription` (String).

#### [MODIFY] [splash_controller.dart](file:///f:/servly/lib/features/splash/presentation/controllers/splash_controller.dart) & [splash_screen.dart](file:///f:/servly/lib/features/splash/presentation/screens/splash_screen.dart)
- Implement startup session gate:
  - Fetch Firebase currentUser & Firestore profile via `AuthController`.
  - If no authenticated user -> `AppRoutes.phoneLogin`.
  - If no role -> `AppRoutes.role`.
  - If customer role: incomplete profile -> `AppRoutes.customerProfileSetup`, complete profile -> `AppRoutes.customer`.
  - If worker role: incomplete profile -> `AppRoutes.workerProfileSetup`, complete profile -> `AppRoutes.worker`.

#### [MODIFY] [otp_screen.dart](file:///f:/servly/lib/features/auth/presentation/screens/otp_screen.dart)
- Remove visible counting timer text ("You can request a new code in 00:59" / "Please wait"). Keep internal cooldown for resend button availability.
- On successful OTP verification, inspect user state and route directly to appropriate destination (Role Selection, Profile Setup, or Home).

#### [MODIFY] [role_selection_screen.dart](file:///f:/servly/lib/features/role/presentation/screens/role_selection_screen.dart)
- When worker role is selected, check if worker profile is complete. If incomplete, route to `AppRoutes.workerProfileSetup`.

---

### Worker Profile & Verification (Phase 3)

#### [NEW] [worker_profile_setup_screen.dart](file:///f:/servly/lib/features/profile/presentation/screens/worker_profile_setup_screen.dart)
- Collect full name, read-only verified phone, profile photo, CNIC image, selfie image, permanent address (house, street, town, area, city), services provided (multi-select), years of experience, description.
- Submit updates Firestore `users` document with `workerProfileComplete: true` and `verificationStatus: 'pending'`.
- Route to `AppRoutes.worker`.

#### [MODIFY] [worker_home_screen.dart](file:///f:/servly/lib/features/worker/presentation/screens/worker_home_screen.dart) & [worker_home_controller.dart](file:///f:/servly/lib/features/worker/presentation/controllers/worker_home_controller.dart)
- Display a "Verification Pending" banner if `verificationStatus == 'pending'`.

---

### Phase 1 & Active Worker Job Lifecycle

#### [NEW] [worker_active_job_screen.dart](file:///f:/servly/lib/features/worker/presentation/screens/worker_active_job_screen.dart)
- Screen showing service, customer name, address, landmark, accepted price, booking ID, status.
- Primary Action Button handles job progress:
  - `workerSelected` -> "Start Journey": updates status to `workerArriving` in Firestore, starts `WorkerLocationPublisher`.
  - `workerArriving` -> "I Have Arrived": updates status to `arrived` in Firestore.
  - `arrived` -> "Start Service": updates status to `inProgress` in Firestore.
  - `inProgress` -> "Complete Service": updates status to `completed` in Firestore, stops `WorkerLocationPublisher`, clears accepted offer, returns to Worker Home.
- Listens to booking status updates. If cancelled by customer, alerts worker and pops screen cleanly.

#### [MODIFY] [worker_home_screen.dart](file:///f:/servly/lib/features/worker/presentation/screens/worker_home_screen.dart)
- Add navigation guard `_openingAcceptedJob`.
- Automatically navigate to `WorkerActiveJobScreen` when Firestore emits an accepted offer for current worker UID while screen is mounted and visible.

---

### Phase 2 & 2B: Customer Active Booking & Cancellation

#### [MODIFY] [firestore_booking_service.dart](file:///f:/servly/lib/features/booking/data/services/firestore_booking_service.dart)
- Add `watchActiveBookingForCustomer(String customerId)` to watch active bookings (`searching`, `workerSelected`, `workerArriving`, `arrived`, `inProgress`).
- Add `cancelBooking({required String bookingId, required String cancelledBy, String? reason})` updating Firestore status to `cancelled`, setting `cancelledBy`, `cancelledAt`, `cancelReason`, and cancelling associated offers.

#### [MODIFY] [customer_home_screen.dart](file:///f:/servly/lib/features/customer/presentation/screens/customer_home_screen.dart) & [customer_home_controller.dart](file:///f:/servly/lib/features/customer/presentation/controllers/customer_home_controller.dart)
- Display compact persistent `Active Booking` card at the top of Customer Home when an active booking exists.
- Show [View Booking] button leading to the active booking / tracking screen.
- Block starting a new booking if an active booking exists with message: "You already have an active booking. Complete or cancel it before booking another service."

#### [MODIFY] [booking_accepted_screen.dart](file:///f:/servly/lib/features/booking/presentation/screens/booking_accepted_screen.dart) & [customer_tracking_screen.dart](file:///f:/servly/lib/features/tracking/presentation/screens/customer_tracking_screen.dart)
- Add "Cancel Booking" option when status is eligible (`searching`, `workerSelected`, `workerArriving`).

---

### Phase 6: Clean Stale Requests & Duplicate Offers

#### [MODIFY] [firestore_booking_service.dart](file:///f:/servly/lib/features/booking/data/services/firestore_booking_service.dart)
- Filter out non-active / cancelled / completed / expired requests in `watchSearchingJobRequests()`.

---

## Verification Plan

### Automated Verification
- Run `dart format .` across all touched files.
- Run `flutter analyze` to ensure zero compilation errors and warnings.

### Manual / System Flow Verification
1. **Returning User Splash Flow**: Verify app start bypasses phone login & onboarding if user is logged in.
2. **Worker Onboarding**: New worker -> role selection -> worker profile setup -> worker home with pending status banner.
3. **Offer Acceptance & Auto-Open**: Customer accepts offer -> worker home automatically navigates to `WorkerActiveJobScreen`.
4. **Worker Active Job Pipeline**: Start Journey -> Arrived -> Start Service -> Complete Service. Verify live Supabase tracking starts on journey start and stops on completion.
5. **Customer Home Active Booking Guard**: Verify active booking card appears on Customer Home, [View Booking] works, starting new booking shows warning SnackBar.
6. **Customer Cancellation**: Customer cancels eligible booking -> booking becomes `cancelled`, offers updated, live tracking stops.
7. **OTP Screen**: Verify no counting timer text is shown while resend cooldown remains active.
