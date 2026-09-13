function text(value) {
  return typeof value === 'string' && value.trim() ? value.trim() : null;
}

export function resolveJourneyRouteAuthorization({
  bookingId,
  booking,
  callerId,
}) {
  const normalizedBookingId = text(bookingId);
  const normalizedCallerId = text(callerId);
  if (
    !normalizedBookingId ||
    !normalizedCallerId ||
    booking == null ||
    typeof booking !== 'object'
  ) {
    return null;
  }

  const customerId = text(booking.customerId);
  const workerId = text(booking.selectedWorkerId);
  if (
    !customerId ||
    !workerId ||
    text(booking.status) !== 'workerArriving'
  ) {
    return null;
  }

  if (normalizedCallerId !== customerId && normalizedCallerId !== workerId) {
    return null;
  }
  return Object.freeze({ customerId, workerId });
}