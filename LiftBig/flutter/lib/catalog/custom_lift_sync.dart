import 'package:drift/drift.dart';

import '../data/app_database.dart';
import 'custom_library.dart';

Map<String, Object?> customLiftToSyncMap(CustomLift row) {
  return customLiftToExportMap(
    id: row.id,
    name: row.name,
    muscleGroups: decodeStringListJson(row.muscleGroupsJson),
    tags: decodeStringListJson(row.tagsJson),
    equipment: row.equipment,
    summary: row.summary,
    isCardio: row.isCardio,
    iconKey: row.iconKey,
    instructions: decodeStringListJson(row.instructionsJson),
    tips: decodeStringListJson(row.tipsJson),
    cues: decodeStringListJson(row.cuesJson),
    tutorialUrl: row.tutorialUrl,
    createdAt: row.createdAt,
    updatedAt: row.updatedAt,
  );
}

CustomLiftsCompanion? customLiftFromSyncMap(Map<String, Object?> raw) {
  final id = '${raw['id'] ?? ''}'.trim();
  final name = '${raw['name'] ?? ''}'.trim();
  if (id.isEmpty || name.isEmpty) return null;
  final createdAt = '${raw['createdAt'] ?? ''}'.trim();
  final updatedAt = '${raw['updatedAt'] ?? ''}'.trim();
  final stamp = updatedAt.isNotEmpty
      ? updatedAt
      : (createdAt.isNotEmpty ? createdAt : DateTime.now().toUtc().toIso8601String());
  return CustomLiftsCompanion.insert(
    id: id,
    name: name,
    muscleGroupsJson: Value(
      encodeStringListJson(_stringList(raw['muscleGroups'])),
    ),
    tagsJson: Value(encodeStringListJson(_stringList(raw['tags']))),
    equipment: Value('${raw['equipment'] ?? ''}'),
    summary: Value('${raw['summary'] ?? ''}'),
    isCardio: Value(raw['isCardio'] == true),
    iconKey: Value(
      '${raw['iconKey'] ?? 'custom'}'.trim().isEmpty
          ? 'custom'
          : '${raw['iconKey']}'.trim(),
    ),
    instructionsJson: Value(
      encodeStringListJson(_stringList(raw['instructions'])),
    ),
    tipsJson: Value(encodeStringListJson(_stringList(raw['tips']))),
    cuesJson: Value(encodeStringListJson(_stringList(raw['cues']))),
    tutorialUrl: Value('${raw['tutorialUrl'] ?? ''}'),
    createdAt: createdAt.isNotEmpty ? createdAt : stamp,
    updatedAt: stamp,
  );
}

List<String> _stringList(Object? raw) {
  if (raw is List) {
    return [
      for (final item in raw)
        if ('$item'.trim().isNotEmpty) '$item'.trim(),
    ];
  }
  if (raw is String) return decodeStringListJson(raw);
  return const [];
}
