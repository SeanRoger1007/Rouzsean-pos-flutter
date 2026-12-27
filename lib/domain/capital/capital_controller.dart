import '../../data/dao/capital_dao.dart';

/// Cash Register and GCash balances stored in the `capital` key/value table.
class CapitalController {
  CapitalController._(this._dao);

  static CapitalController? _instance;

  final CapitalDao _dao;

  static void init(CapitalDao capitalDao) {
    _instance = CapitalController._(capitalDao);
  }

  static CapitalController get instance => _instance!;

  Future<double> getStoreCash() => _dao.getCapital('store_cash');
  Future<void> setStoreCash(double value) =>
      _dao.setCapital('store_cash', value);

  Future<double> getGcashBalance() => _dao.getCapital('gcash_balance');
  Future<void> setGcashBalance(double value) =>
      _dao.setCapital('gcash_balance', value);
}
