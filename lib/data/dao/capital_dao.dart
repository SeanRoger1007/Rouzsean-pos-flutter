import '../database.dart';
import '../database_contents.dart';

/// Key/value store for the Cash Register and GCash balances.
abstract class CapitalDao {
  Future<double> getCapital(String key);
  Future<void> setCapital(String key, double value);
}

class CapitalDaoImpl implements CapitalDao {
  CapitalDaoImpl(this._database);

  final Database _database;

  static const _tCapital = DatabaseContents.tableCapital;

  @override
  Future<double> getCapital(String key) async {
    final rows = await _database.select(
      'SELECT value FROM $_tCapital WHERE key = \'$key\'',
    );
    if (rows.isNotEmpty) {
      return asDouble(rows.first['value']) ?? 0.0;
    }
    return 0.0;
  }

  @override
  Future<void> setCapital(String key, double value) async {
    final safeKey = key.replaceAll("'", "''");
    // Upsert: legacy/restored databases may be missing a key, in which case a
    // plain UPDATE would silently do nothing and the balance would never save.
    await _database.execute(
      'INSERT OR REPLACE INTO $_tCapital (key, value) VALUES (\'$safeKey\', $value)',
    );
  }
}
