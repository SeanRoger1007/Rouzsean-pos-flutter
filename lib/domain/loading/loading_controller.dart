import '../../core/date_time_strategy.dart';
import '../../data/dao/loading_dao.dart';
import 'loading_models.dart';

/// E-loading station business logic (port of `LoadingController`).
///
/// Each provider keeps a wallet balance: restocking adds to it (and costs
/// money), selling load deducts the provider cost from it and earns the
/// selling price.
class LoadingController {
  LoadingController._();

  static LoadingController? _instance;
  static LoadingDao? _loadingDao;

  static bool get isDaoSet => _loadingDao != null;

  static void setLoadingDao(LoadingDao dao) {
    _loadingDao = dao;
    _instance = null;
  }

  static LoadingController get instance {
    if (_loadingDao == null) {
      throw StateError('Loading DAO has not been set');
    }
    return _instance ??= LoadingController._();
  }

  LoadingDao get _dao => _loadingDao!;

  Future<List<LoadingCategory>> getAllCategories() => _dao.getAllCategories();

  Future<int> addCategory(String name) => _dao.addCategory(name);

  Future<bool> deleteCategory(int id) => _dao.deleteCategory(id);

  Future<List<LoadingSubCategory>> getSubCategories(int catId) =>
      _dao.getSubCategories(catId);

  Future<int> addSubCategory(
    int catId,
    String name,
    double cost,
    double price,
  ) => _dao.addSubCategory(catId, name, cost, price);

  Future<bool> deleteSubCategory(int id) => _dao.deleteSubCategory(id);

  Future<void> restock(
    LoadingCategory cat,
    double amountToAdd,
    double amountPaid,
  ) async {
    final newBalance = cat.balance + amountToAdd;
    await _dao.updateBalance(cat.id, newBalance);
    cat.balance = newBalance;

    await _dao.addTransaction(
      LoadingTransaction(
        0,
        cat.id,
        -1,
        'RESTOCK',
        amountToAdd,
        0.0,
        amountPaid,
        DateTimeStrategy.getCurrentTime(),
        'CASH',
      ),
    );
  }

  Future<bool> sell(
    LoadingCategory cat,
    LoadingSubCategory? sub,
    double amountDeducted,
    double amountSold,
    String paymentMethod,
  ) async {
    if (cat.balance < amountDeducted) return false;

    final newBalance = cat.balance - amountDeducted;
    await _dao.updateBalance(cat.id, newBalance);
    cat.balance = newBalance;

    await _dao.addTransaction(
      LoadingTransaction(
        0,
        cat.id,
        sub?.id ?? -1,
        'SALE',
        amountDeducted,
        amountSold,
        0.0,
        DateTimeStrategy.getCurrentTime(),
        paymentMethod,
      ),
    );
    return true;
  }

  Future<List<LoadingTransaction>> getLoadingProfits(
    String startDate,
    String endDate,
  ) => _dao.getTransactions('SALE', startDate, endDate);

  Future<List<LoadingTransaction>> getLoadingRestocks(
    String startDate,
    String endDate,
  ) => _dao.getTransactions('RESTOCK', startDate, endDate);
}
