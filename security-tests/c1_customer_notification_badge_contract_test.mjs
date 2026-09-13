import fs from "node:fs";

const homePath =
  "lib/features/customer/presentation/screens/customer_home_screen.dart";

const headerPath =
  "lib/features/customer/presentation/widgets/customer_header.dart";

const servicePath =
  "lib/features/notifications/data/services/firestore_notification_service.dart";

const screenPath =
  "lib/features/settings/presentation/screens/notifications_screen.dart";

const home = fs.readFileSync(homePath, "utf8");
const header = fs.readFileSync(headerPath, "utf8");
const service = fs.readFileSync(servicePath, "utf8");
const screen = fs.readFileSync(screenPath, "utf8");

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
  home.includes(
    "import '../../../notifications/data/services/firestore_notification_service.dart';"
  ),
  "Customer Home reuses canonical FirestoreNotificationService"
);

check(
  home.includes(
    "serviceLocator<FirestoreNotificationService>()"
  ) &&
    home.includes(".watchForUser(userId)"),
  "Customer Home watches the signed-in user's notification stream"
);

check(
  home.includes(
    "(notification) => notification.readAt == null"
  ),
  "badge unread state uses canonical readAt == null semantics"
);

check(
  home.includes("StreamBuilder<bool>(") &&
    home.includes(
      "hasUnreadNotifications: snapshot.data ?? false"
    ),
  "Customer Header receives live unread state"
);

check(
  header.includes(
    "required this.hasUnreadNotifications"
  ) &&
    header.includes(
      "final bool hasUnreadNotifications;"
    ),
  "CustomerHeader exposes explicit unread state"
);

check(
  header.includes(
    "hasUnread: hasUnreadNotifications"
  ),
  "CustomerHeader forwards unread state to notification button"
);

check(
  header.includes(
    "required this.hasUnread"
  ) &&
    header.includes(
      "final bool hasUnread;"
    ),
  "notification button owns explicit unread state"
);

check(
  header.includes(
    "if (hasUnread)"
  ),
  "notification dot renders only when unread notifications exist"
);

check(
  service.includes(
    "readAt: readAt is Timestamp ? readAt.toDate() : null"
  ) &&
    service.includes(
      "transaction.update(reference, {'readAt': FieldValue.serverTimestamp()});"
    ),
  "existing notification read-state source remains canonical"
);

check(
  screen.includes(
    ".where((notification) => notification.readAt == null)"
  ) &&
    screen.includes(
      "await service.markRead("
    ),
  "Notifications screen and Home badge use the same unread contract"
);

console.log("");
console.log(
  `C1.4 CUSTOMER NOTIFICATION BADGE: ${passed}/10 PASSED`
);