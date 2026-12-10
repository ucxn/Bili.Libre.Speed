extension DurationExtension on Duration {
  /// Returns clamp of [Duration] between [min] and [max].
  Duration clamp(Duration min, Duration max) {
    if (this < min) return min;
    if (this > max) return max;
    return this;
  }

  /// Returns a [String] representation of [Duration].
  String label({Duration? reference}) {
    final refUs = (reference ?? this).inMicroseconds;
    final totalSeconds = inSeconds;
    if (refUs <= Duration.microsecondsPerHour) {
      final minutes = totalSeconds ~/ 60;
      final seconds = totalSeconds - minutes * 60;
      return '${minutes.toString().padLeft(2, '0')}:'
          '${seconds.toString().padLeft(2, '0')}';
    }
    if (refUs <= Duration.microsecondsPerDay) {
      final hours = totalSeconds ~/ 3600;
      final rem = totalSeconds - hours * 3600;
      final minutes = rem ~/ 60;
      final seconds = rem - minutes * 60;
      return '${hours.toString().padLeft(2, '0')}:'
          '${minutes.toString().padLeft(2, '0')}:'
          '${seconds.toString().padLeft(2, '0')}';
    }
    final days = totalSeconds ~/ 86400;
    final daySeconds = totalSeconds - days * 86400;
    final hours = daySeconds ~/ 3600;
    final hourSeconds = daySeconds - hours * 3600;
    final minutes = hourSeconds ~/ 60;
    final seconds = hourSeconds - minutes * 60;
    return '${days.toString().padLeft(3, '0')}:'
        '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }
}
