import fs from "node:fs";

const path =
  "lib/features/customer/presentation/screens/customer_home_screen.dart";

const source = fs.readFileSync(path, "utf8");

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
  source.includes(
    "import '../../../chat/domain/chat_arguments.dart';"
  ),
  "Customer Home imports ChatArguments"
);

check(
  source.includes(
    "final bookingId = _customerController.activeBookingId;"
  ),
  "Customer Chat uses canonical activeBookingId"
);

check(
  source.includes(
    "!_customerController.hasSelectedWorker"
  ),
  "Customer Chat remains gated until worker selection"
);

check(
  source.includes("AppRoutes.chat,"),
  "Customer Chat navigates to canonical chat route"
);

check(
  source.includes(
    "arguments: ChatArguments(bookingId: bookingId),"
  ),
  "Customer Chat supplies booking-scoped ChatArguments"
);

check(
  !source.includes(
    "_showMessage('Open your active booking to access worker chat.');"
  ),
  "old dead-end message is removed"
);

check(
  source.includes(
    "'Chat becomes available after a worker accepts your booking.'"
  ),
  "pre-acceptance guard message remains"
);

check(
  source.includes("case 2:") &&
    source.includes("_openCustomerChat();"),
  "bottom navigation Chat tab remains wired"
);

console.log("");
console.log(
  `C1.3 CUSTOMER CHAT NAVIGATION: ${passed}/8 PASSED`
);