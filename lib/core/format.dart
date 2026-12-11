/// "Today, 10:30am" / "Yesterday, 4:05pm" / "12 Mar, 9:00am" / "Never".
String formatLastStudied(DateTime? t, DateTime now) {
  if (t == null) return 'Never';
  final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
  final time =
      '$h:${t.minute.toString().padLeft(2, '0')}${t.hour < 12 ? 'am' : 'pm'}';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(t.year, t.month, t.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Today, $time';
  if (diff == 1) return 'Yesterday, $time';
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${t.day} ${months[t.month - 1]}, $time';
}

/// "in 10 min", "in 3 hours", "in 2 days" for how long until [d].
String formatUntil(Duration d) {
  if (d.inMinutes < 1) return 'now';
  if (d.inMinutes < 60) return 'in ${d.inMinutes} min';
  if (d.inHours < 24) {
    return 'in ${d.inHours} ${d.inHours == 1 ? 'hour' : 'hours'}';
  }
  return 'in ${d.inDays} ${d.inDays == 1 ? 'day' : 'days'}';
}
