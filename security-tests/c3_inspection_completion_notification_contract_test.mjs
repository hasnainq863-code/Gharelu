import fs from "node:fs";

const path =
  "lib/features/booking/data/services/firestore_booking_service.dart";

const source = fs.readFileSync(path, "utf8");

function section(startMarker, endMarker) {
  const start = source.indexOf(startMarker);

  if (start < 0) {
    throw new Error(`Missing start marker: ${startMarker}`);
  }

  const end = source.indexOf(endMarker, start);

  if (end <= start) {
    throw new Error(`Missing end marker: ${endMarker}`);
  }

  return source.slice(start, end);
}

const inspection = section(
  "Future<void> finishTradeInspectionByWorker({",
  "Future<void> sendTradeRepairQuote({",
);

const helper = section(
  "void _finishTradeWithoutRepair({",
  "void _ensureTradeQuoteVersion(",
);

const normalCompletion = section(
  "Future<void> completeBookingByWorker({",
  "Future<void> cancelBooking({",
);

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
  inspection.includes("stage: TradeStage.inspectionFinished"),
  "Worker inspection finish still uses canonical inspectionFinished completion",
);

check(
  inspection.includes("final customerId = data['customerId'] as String?;"),
  "inspection finish derives the canonical booking Customer",
);

check(
  inspection.includes(
    "final eventId = '${bookingId}_serviceCompleted_$customerId';",
  ),
  "inspection completion uses canonical deterministic notification ID",
);

check(
  inspection.includes("ServlyNotificationType.serviceCompleted"),
  "inspection completion emits canonical serviceCompleted notification",
);

check(
  inspection.includes("title: 'Service completed'"),
  "inspection completion preserves canonical notification title",
);

check(
  inspection.includes(
    "body: 'Your service was marked complete. You can leave a review.'",
  ),
  "inspection completion preserves canonical notification body",
);

check(
  inspection.includes("senderId: workerId"),
  "inspection completion notification is authored by assigned Worker",
);

check(
  !helper.includes("_notificationWriter"),
  "shared no-repair helper remains notification-free for Customer/timeout callers",
);

check(
  normalCompletion.includes("ServlyNotificationType.serviceCompleted"),
  "normal Worker completion notification remains intact",
);

check(
  !inspection.includes("completionPrice") &&
    !inspection.includes("newPrice") &&
    !inspection.includes("price:"),
  "inspection completion introduces no new completion-price input",
);

console.log("");
console.log(
  `C3.1 INSPECTION COMPLETION NOTIFICATION: ${passed}/10 PASSED`,
);