/*
Commentary for this file

Signed-in user state, the equivalent of $_SESSION in the PHP version. signIn() also tells the repository who the
actor is, which is what makes the role checks in Repo work. shellTab and the focus notifiers let one screen switch the
bottom tab of the role shell or pre-select an order on another tab (for example after pressing Beli).
*/

import 'package:flutter/foundation.dart';

import '../core/types.dart';
import '../data/repository.dart';

final ValueNotifier<int> shellTab = ValueNotifier<int>(0);
final ValueNotifier<int?> focusOrderId = ValueNotifier<int?>(null);
final ValueNotifier<int?> focusComplaintOrderId = ValueNotifier<int?>(null);

class Session extends ChangeNotifier {
  Row? user;

  bool get loggedIn => user != null;
  int get id => asInt(user?['id']);
  String get role => asStr(user?['role']);
  String get nama => asStr(user?['nama']);

  void signIn(Row u) {
    user = Map<String, Object?>.from(u);
    repo.setActor(user);
    shellTab.value = 0;
    notifyListeners();
  }

  void signOut() {
    user = null;
    repo.setActor(null);
    shellTab.value = 0;
    focusOrderId.value = null;
    focusComplaintOrderId.value = null;
    notifyListeners();
  }

  Future<bool> revalidate() async {
    if (user == null) return true;
    final ok = await repo.isUserActive(id);
    if (!ok) signOut();
    return ok;
  }
}

final Session session = Session();
