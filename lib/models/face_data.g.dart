// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'face_data.dart';

// **************************************************************************
// TypeAdapterGenerator
// **************************************************************************

class FaceDataAdapter extends TypeAdapter<FaceData> {
  @override
  final int typeId = 0;

  @override
  FaceData read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return FaceData(
      name: fields[0] as String,
      embedding: (fields[1] as List).cast<double>(),
      createdAt: fields[2] as DateTime,
      imagePath: fields[3] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, FaceData obj) {
    writer
      ..writeByte(4)
      ..writeByte(0)
      ..write(obj.name)
      ..writeByte(1)
      ..write(obj.embedding)
      ..writeByte(2)
      ..write(obj.createdAt)
      ..writeByte(3)
      ..write(obj.imagePath);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FaceDataAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
