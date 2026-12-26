import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the tabs keep a phone's history (internal 1177, 1178, 1183): pages opened from
/// Home stack on it, from a page on that page, and nothing opens another tab. The shell says
/// so as it lays out a window under the phone's width; the unfolded Duo, the iPad and the Mac
/// keep their tabs and history.
final phoneHistoryProvider = NotifierProvider<PhoneHistory, bool>(PhoneHistory.new);

class PhoneHistory extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool phone) {
    if (state != phone) state = phone;
  }
}
