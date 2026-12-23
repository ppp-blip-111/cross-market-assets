import 'dart:convert';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/holding.dart';
import '../models/holding_snapshot.dart';
import '../models/portfolio_history.dart';

/// 本地 SQLite 数据库管理类
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static const _dbName = 'cross_market_assets.db';
  static const _dbVersion = 1;

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, _dbName);
    return openDatabase(
      path,
      version: _dbVersion,
      onCreate: _onCreate,
    );
  }

  Future<void> _onCreate(Database db, int version) async {
    // 1. 持仓表（id 为主键，允许同一 code 在不同来源下独立存在）
    await db.execute('''
      CREATE TABLE holdings (
        id TEXT PRIMARY KEY,
        code TEXT NOT NULL,
        name TEXT NOT NULL,
        market TEXT NOT NULL,
        source TEXT NOT NULL,
        currency TEXT NOT NULL,
        locked_shares REAL NOT NULL,
        locked_cost REAL NOT NULL,
        latest_price REAL NOT NULL,
        prev_close REAL DEFAULT 0,
        updated_at TEXT NOT NULL
      )
    ''');

    // 2. 单标的快照更新记录表
    await db.execute('''
      CREATE TABLE holding_snapshots (
        id TEXT PRIMARY KEY,
        holding_id TEXT NOT NULL,
        snapshot_value REAL NOT NULL,
        snapshot_profit REAL NOT NULL,
        snapshot_price REAL NOT NULL,
        locked_shares REAL NOT NULL,
        locked_cost REAL NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_snapshots_holding_id ON holding_snapshots(holding_id)',
    );

    // 3. 全盘历史曲线快照表
    await db.execute('''
      CREATE TABLE portfolio_history (
        date TEXT PRIMARY KEY,
        total_value_cny REAL NOT NULL,
        total_cost_cny REAL NOT NULL,
        total_profit_cny REAL NOT NULL,
        total_value_usd REAL NOT NULL,
        total_cost_usd REAL NOT NULL,
        total_profit_usd REAL NOT NULL,
        usd_cny_rate REAL NOT NULL
      )
    ''');
  }

  // ==================== Holdings CRUD ====================

  Future<List<Holding>> getAllHoldings() async {
    final db = await database;
    final maps = await db.query(
      'holdings',
      orderBy: 'updated_at DESC',
    );
    return maps.map(Holding.fromMap).toList();
  }

  /// 新增或更新持仓，并同步插入一条快照记录
  Future<void> saveHoldingWithSnapshot(
    Holding holding,
    HoldingSnapshot snapshot,
  ) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.insert(
        'holdings',
        holding.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      await txn.insert(
        'holding_snapshots',
        snapshot.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  /// 仅更新最新行情价格与时间
  Future<void> updateHoldingPrice({
    required String id,
    required double latestPrice,
    required double prevClose,
    required String updatedAt,
    String? name,
  }) async {
    final db = await database;
    final values = <String, Object?>{
      'latest_price': latestPrice,
      'prev_close': prevClose,
      'updated_at': updatedAt,
    };
    if (name != null && name.isNotEmpty) {
      values['name'] = name;
    }
    await db.update(
      'holdings',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// 删除整条持仓及其关联的所有快照记录
  Future<void> deleteHolding(String holdingId) async {
    final db = await database;
    await db.transaction((txn) async {
      await txn.delete(
        'holding_snapshots',
        where: 'holding_id = ?',
        whereArgs: [holdingId],
      );
      await txn.delete(
        'holdings',
        where: 'id = ?',
        whereArgs: [holdingId],
      );
    });
  }

  // ==================== Holding Snapshots CRUD ====================

  Future<List<HoldingSnapshot>> getSnapshotsByHoldingId(
    String holdingId,
  ) async {
    final db = await database;
    final maps = await db.query(
      'holding_snapshots',
      where: 'holding_id = ?',
      whereArgs: [holdingId],
      orderBy: 'created_at DESC',
    );
    return maps.map(HoldingSnapshot.fromMap).toList();
  }

  Future<void> deleteSnapshot(String snapshotId) async {
    final db = await database;
    await db.delete(
      'holding_snapshots',
      where: 'id = ?',
      whereArgs: [snapshotId],
    );
  }

  // ==================== Portfolio History CRUD ====================

  /// 按 YYYY-MM-DD 插入或覆盖更新当日全盘快照
  Future<void> upsertPortfolioHistory(PortfolioHistory history) async {
    final db = await database;
    await db.insert(
      'portfolio_history',
      history.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<List<PortfolioHistory>> getAllPortfolioHistory() async {
    final db = await database;
    final maps = await db.query(
      'portfolio_history',
      orderBy: 'date ASC',
    );
    return maps.map(PortfolioHistory.fromMap).toList();
  }

  Future<void> deletePortfolioHistory(String date) async {
    final db = await database;
    await db.delete(
      'portfolio_history',
      where: 'date = ?',
      whereArgs: [date],
    );
  }

  // ==================== JSON 导出 / 导入备份 ====================

  Future<String> exportAllToJson() async {
    final db = await database;
    final holdings = await db.query('holdings');
    final snapshots = await db.query('holding_snapshots');
    final history = await db.query('portfolio_history', orderBy: 'date ASC');

    final payload = {
      'version': _dbVersion,
      'exported_at': DateTime.now().toIso8601String(),
      'holdings': holdings,
      'holding_snapshots': snapshots,
      'portfolio_history': history,
    };
    return const JsonEncoder.withIndent('  ').convert(payload);
  }

  Future<void> importAllFromJson(String jsonString) async {
    final decoded = jsonDecode(jsonString);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('备份 JSON 格式不正确，根节点必须是对象');
    }

    final holdingsRaw = decoded['holdings'];
    final snapshotsRaw = decoded['holding_snapshots'];
    final historyRaw = decoded['portfolio_history'];

    if (holdingsRaw is! List ||
        snapshotsRaw is! List ||
        historyRaw is! List) {
      throw const FormatException(
        '备份数据缺少 holdings、holding_snapshots 或 portfolio_history 字段',
      );
    }

    // 预校验每条记录能否反序列化，避免写到一半失败
    final holdings = holdingsRaw
        .map((e) => Holding.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();
    final snapshots = snapshotsRaw
        .map(
          (e) => HoldingSnapshot.fromMap(Map<String, dynamic>.from(e as Map)),
        )
        .toList();
    final histories = historyRaw
        .map(
          (e) => PortfolioHistory.fromMap(Map<String, dynamic>.from(e as Map)),
        )
        .toList();

    final db = await database;
    await db.transaction((txn) async {
      await txn.delete('holdings');
      await txn.delete('holding_snapshots');
      await txn.delete('portfolio_history');

      for (final h in holdings) {
        await txn.insert('holdings', h.toMap());
      }
      for (final s in snapshots) {
        await txn.insert('holding_snapshots', s.toMap());
      }
      for (final p in histories) {
        await txn.insert('portfolio_history', p.toMap());
      }
    });
  }
}
