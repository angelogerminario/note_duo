/// "24 KB", "5.1 MB": a file's size as the file managers count it (thousands).
String fileSizeText(int bytes) {
  if (bytes < 1000) return '$bytes bytes';
  var size = bytes / 1000;
  for (final unit in ['KB', 'MB', 'GB']) {
    if (size < 999.5 || unit == 'GB') {
      final text = unit == 'KB' || size >= 100 ? '${size.round()}' : size.toStringAsFixed(1);
      return '${text.replaceFirst(RegExp(r'\.0$'), '')} $unit';
    }
    size /= 1000;
  }
  return '';
}
