/// A user-created personal radio collection.
///
/// The collection [id] is persistent local identity and is stored
/// independently of the display [name]; renaming never changes the ID.
class RadioCollection {
  const RadioCollection({
    required this.id,
    required this.name,
    required this.stationIds,
  });

  /// Persistent local collection identity.
  final String id;

  /// User-defined display name.
  final String name;

  /// Ordered unique station IDs ([RadioStation.stationId] values).
  final List<String> stationIds;

  factory RadioCollection.fromJson(Map<String, dynamic> json) =>
      RadioCollection(
        id: json['id'] as String,
        name: json['name'] as String,
        stationIds:
            ((json['stationIds'] as List<dynamic>?) ?? const <dynamic>[])
                .whereType<String>()
                .toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'stationIds': stationIds,
      };

  RadioCollection copyWith({String? name, List<String>? stationIds}) =>
      RadioCollection(
        id: id,
        name: name ?? this.name,
        stationIds: stationIds ?? this.stationIds,
      );
}
