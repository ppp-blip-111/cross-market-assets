/// 单标的快照更新记录模型，对应 SQLite 表 `holding_snapshots`
class HoldingSnapshot {
  final String id;
  final String holdingId;
  final double snapshotValue;
  final double snapshotProfit;
  final double snapshotPrice;
  final double lockedShares;
  final double lockedCost;
  final String createdAt;

  const HoldingSnapshot({
    required this.id,
    required this.holdingId,
    required this.snapshotValue,
    required this.snapshotProfit,
    required this.snapshotPrice,
    required this.lockedShares,
    required this.lockedCost,
    required this.createdAt,
  });

  double get profitRate => lockedCost == 0 ? 0.0 : snapshotProfit / lockedCost;

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'holding_id': holdingId,
      'snapshot_value': snapshotValue,
      'snapshot_profit': snapshotProfit,
      'snapshot_price': snapshotPrice,
      'locked_shares': lockedShares,
      'locked_cost': lockedCost,
      'created_at': createdAt,
    };
  }

  factory HoldingSnapshot.fromMap(Map<String, dynamic> map) {
    return HoldingSnapshot(
      id: map['id'] as String,
      holdingId: map['holding_id'] as String,
      snapshotValue: (map['snapshot_value'] as num).toDouble(),
      snapshotProfit: (map['snapshot_profit'] as num).toDouble(),
      snapshotPrice: (map['snapshot_price'] as num).toDouble(),
      lockedShares: (map['locked_shares'] as num).toDouble(),
      lockedCost: (map['locked_cost'] as num).toDouble(),
      createdAt: map['created_at'] as String,
    );
  }
}
