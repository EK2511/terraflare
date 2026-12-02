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

  void back() {
    if (history.isNotEmpty) {
      loc = history.removeLast();
      notifyListeners();
    }
  }
}
