import '../../data/dao/sale_dao.dart';
import 'sale.dart';

/// Book that keeps sale records (singleton, like the original).
class SaleLedger {
  SaleLedger._();

  static SaleLedger? _instance;
  static SaleDao? _saleDao;

  static bool get isDaoSet => _saleDao != null;

  static void setSaleDao(SaleDao dao) {
    _saleDao = dao;
    _instance = null;
  }

  static SaleLedger get instance => _instance ??= SaleLedger._();

  SaleDao get _dao => _saleDao!;

  Future<List<Sale>> getAllSale() => _dao.getAllSale();

  Future<Sale?> getSaleById(int id) => _dao.getSaleById(id);

  Future<void> clearSaleLedger() => _dao.clearSaleLedger();

  Future<List<Sale>> getAllSaleDuring(DateTime start, DateTime end) =>
      _dao.getAllSaleDuring(start, end);

  Future<SaleSummary> getSaleSummaryDuring(DateTime start, DateTime end) =>
      _dao.getSaleSummaryDuring(start, end);
}
