# Servly Phase 2 UI and route audit

Audit date: 2026-08-22 (Asia/Karachi)  
Scope: current V1 Flutter routes and their destination screens  
Status: targeted local fixes complete; real-device visual verification remains manual

## Method and coverage

The authoritative `AppRoutes` declarations were compared with every `AppRouter.onGenerateRoute` case and destination import. All 32 declared routes now have exactly one router case. Every routed screen source was inspected for safe-area behavior, scroll/keyboard safety where content can exceed the viewport, current design-system use, loading/error/empty behavior, and user-visible encoding damage.

Route groups reviewed:

- startup/authentication: splash, onboarding, phone login, password login, OTP, password setup;
- capability/profile/home: role selection, customer setup, worker setup, customer home, worker home;
- marketplace: service type, booking details, booking location, worker search, booking accepted, customer tracking, worker active job, send worker offer;
- history/communication: booking history, booking-history detail, chat, notifications;
- settings/legal: settings, language, support, privacy, community standards, terms, account deletion, restricted account;
- administration: admin console.

All 32 routed screen sources retain `SafeArea`. Content-heavy and form destinations retain scrolling rather than receiving a broad layout rewrite. The existing liquid-glass design system and business-state presentation were preserved.

## Defects corrected

1. `AppRoutes.bookingLocation` was declared and called from booking details, and `BookingLocationScreen` existed, but the router had no import/case. The route now validates a `BookingDraft`, forwards it to the destination, and fails closed with the existing invalid-request placeholder for a wrong argument type.
2. `WorkerOfferCard` overflowed by 22 px at a 320 x 568 logical-pixel phone size with text scale 1.3. The existing horizontal header is unchanged at normal/large widths; below 300 px of card content width, only the price block stacks below the worker identity. Offer data and acceptance behavior are unchanged.
3. Visible mojibake was repaired in booking details, worker active job, settings, support, and terms. Stable source escapes now render the intended en dash, bullet, apostrophe, and middle-dot characters. Legal/product wording was not rewritten.

## Automated evidence

- `security-tests/phase2_ui_release_contract_test.mjs`: route parity, typed booking-location routing, mojibake scan across Flutter sources/tests, stable Unicode escape assertions, and SafeArea coverage.
- `test/phase2_ui_release_test.dart`: typed route behavior; offer card at 320 x 568 with text scale 1.3 and 430 x 932; small-phone scrolling for Terms and Support.

## Preserved behavior

- Existing offer/search countdowns and expired/withdrawn terminal presentation remain governed by the Phase 1 controller/model rules.
- First Worker-mode entry still uses the existing setup gate and prefilling path.
- No admin authorization, booking, pricing, tracking, notification, legal, or cancellation behavior changed during UI work.
- No social authentication, V1 financial system, wallet, balance, commission, or cancellation-penalty language was added.

## Remaining manual UI validation

Run on at least one small and one large physical Android phone plus one small and one large physical iPhone. Exercise keyboard-visible auth/profile/offer flows, system font scaling, camera/photo pickers, permission denial/retry, notification deep links, tracking map/location denial, and light/dark/system accessibility settings. Automated widget tests do not prove OEM rendering, keyboard insets, native pickers, GPS, push delivery, or iOS safe-area behavior on real hardware.