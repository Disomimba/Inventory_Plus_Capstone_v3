import '../services/store_access_service.dart' show StoreDayHours;

/// The clock hours (0–23) a day's store hours cover, as whole hour slots:
/// 7:00 AM–6:00 PM gives 7..17 (the 6 PM slot would be after closing), while
/// 7:30 AM–6:15 PM gives 7..18.
///
/// Returns null when the store is closed that day, the times can't be read, or
/// the hours run past midnight; the chart then shows the whole day.
({int first, int last})? storeChartHours(StoreDayHours? day) {
  if (day == null || day.closed) return null;
  final open = _minutes(day.openingTime);
  final close = _minutes(day.closingTime);
  if (open == null || close == null || close <= open) return null;
  return (first: open ~/ 60, last: (close - 1) ~/ 60);
}

/// The hours the hourly sales chart shows, in order: the store's hours, widened
/// to include any hour that has sales so no sale is hidden. Without store
/// hours it is the whole day.
List<int> hourlyChartHours({
  required ({int first, int last})? storeHours,
  required Iterable<int> hoursWithSales,
}) {
  if (storeHours == null) return [for (var h = 0; h < 24; h++) h];
  var first = storeHours.first;
  var last = storeHours.last;
  for (final hour in hoursWithSales) {
    if (hour < 0 || hour > 23) continue;
    if (hour < first) first = hour;
    if (hour > last) last = hour;
  }
  return [for (var h = first; h <= last; h++) h];
}

int? _minutes(String value) {
  final parts = value.trim().split(':');
  final hour = int.tryParse(parts.first);
  final minute = parts.length > 1 ? int.tryParse(parts[1]) : 0;
  if (hour == null || minute == null) return null;
  if (hour < 0 || hour > 24 || minute < 0 || minute > 59) return null;
  return (hour * 60 + minute).clamp(0, 24 * 60);
}
