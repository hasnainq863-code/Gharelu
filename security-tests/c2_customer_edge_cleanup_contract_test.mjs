import fs from "node:fs";

const controllerPath =
  "lib/features/customer/presentation/controllers/customer_home_controller.dart";

const routesPath =
  "lib/core/routes/app_routes.dart";

const routerPath =
  "lib/app/app_router.dart";

const detailsPath =
  "lib/features/booking/presentation/screens/booking_details_screen.dart";

const pickerPath =
  "lib/features/booking/presentation/screens/booking_location_picker_screen.dart";

const upcomingPath =
  "lib/features/booking/presentation/screens/upcoming_booking_screen.dart";

const controller = fs.readFileSync(controllerPath, "utf8");
const routes = fs.readFileSync(routesPath, "utf8");
const router = fs.readFileSync(routerPath, "utf8");
const details = fs.readFileSync(detailsPath, "utf8");
const picker = fs.readFileSync(pickerPath, "utf8");
const upcoming = fs.readFileSync(upcomingPath, "utf8");

let passed = 0;

function check(condition, message) {
  if (!condition) {
    console.error(`FAIL: ${message}`);
    process.exit(1);
  }

  passed += 1;
  console.log(`PASS ${passed}: ${message}`);
}

check(
  controller.includes(
    "_activeBookingError == null"
  ),
  "new booking guard fails closed when active-booking verification errors"
);

check(
  controller.includes(
    "if (_activeBookingError != null)"
  ) &&
    controller.includes(
      "return _activeBookingError;"
    ),
  "Customer receives the canonical active-booking verification error"
);

check(
  controller.includes(
    "return !hasActiveBooking"
  ) &&
    controller.includes(
      "!_isActiveBookingLoading"
    ),
  "existing active-booking and loading guards remain"
);

check(
  !routes.includes(
    "static const String bookingLocation"
  ),
  "obsolete booking-location route constant is removed"
);

check(
  !router.includes(
    "case AppRoutes.bookingLocation:"
  ),
  "obsolete booking-location router case is removed"
);

check(
  !router.includes(
    "booking_location_screen.dart"
  ),
  "obsolete BookingLocationScreen router import is removed"
);

check(
  details.includes(
    "BookingLocationPickerScreen("
  ),
  "merged Booking Details still uses the current map picker"
);

check(
  details.includes(
    "serviceLocator<BookingLocationController>()"
  ),
  "merged Booking Details still uses canonical location controller"
);

check(
  fs.existsSync(pickerPath) &&
    picker.includes(
      "class BookingLocationPickerScreen"
    ),
  "current map-location picker remains intact"
);

check(
  !upcoming.includes("\u00c2") &&
    !upcoming.includes("\u00e2"),
  "Upcoming Booking source has no actual UTF-8 mojibake"
);

console.log("");
console.log(
  `C2.1 CUSTOMER EDGE CLEANUP: ${passed}/10 PASSED`
);