import 'package:flutter/foundation.dart';

const sectionRole = {
  'citizen': 'citizen',
  'officer': 'officer',
  'firefighters': 'firefighter',
  'ems': 'ems',
  'agency': 'agency',
  'admin': 'admin',
};

class Loc {
  final String sec;
  final int i;
  const Loc(this.sec, this.i);
  @override
  bool operator ==(Object other) =>
      other is Loc && other.sec == sec && other.i == i;
  @override
  int get hashCode => Object.hash(sec, i);
}

/// Native application entry state. Detail pages use Navigator routes.
class AppFlow extends ChangeNotifier {
  AppFlow();
  Loc loc = const Loc('shared', 0);
  final history = <Loc>[];
  Loc home(String section) => Loc(section, 0);
  void go(Loc next, {bool push = true}) {
    if (push && next != loc) history.add(loc);
    loc = next;
    notifyListeners();
  }

  /// After logout: show the role picker, with the welcome screen (create account /
  /// login) underneath it so Back returns there instead of leaving the app.
  void toRolePicker() {
    history
      ..clear()
      ..add(const Loc('shared', 4));
    loc = const Loc('shared', 11);
    notifyListeners();
  }

  void back() {
    if (history.isNotEmpty) {
      loc = history.removeLast();
      notifyListeners();
    }
  }
}
