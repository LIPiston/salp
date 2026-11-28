class RecentConnection {
  const RecentConnection(
    this.hostId,
    this.kind,
    this.lastConnectedAt,
    this.count,
  );
  final String hostId, kind;
  final DateTime lastConnectedAt;
  final int count;
  String get id => '$hostId:$kind';
  Map<String, dynamic> toJson() => {
    'hostId': hostId,
    'kind': kind,
    'at': lastConnectedAt.toUtc().toIso8601String(),
    'count': count,
  };
  factory RecentConnection.fromJson(Map<String, dynamic> json) =>
      RecentConnection(
        json['hostId'] as String,
        json['kind'] as String,
        DateTime.parse(json['at'] as String),
        json['count'] as int,
      );
}
