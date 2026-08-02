import 'booking_draft.dart';

class WorkerSearchArguments {
  const WorkerSearchArguments({
    required this.bookingId,
    required this.draft,
  });

  final String bookingId;
  final BookingDraft draft;
}