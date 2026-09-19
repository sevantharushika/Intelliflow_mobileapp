class DeviceModel {
  final String id;
  final int ward;
  final int bed;
  final String patient;
  final String status;

  DeviceModel({
    required this.id,
    required this.ward,
    required this.bed,
    required this.patient,
    required this.status,
  });

  factory DeviceModel.fromMap(String id, Map<dynamic, dynamic> map) {
    return DeviceModel(
      id: id,
      ward: map["ward"] ?? 0,
      bed: map["bed"] ?? 0,
      patient: map["patient"] ?? "Empty",
      status: map["status"] ?? "Offline",
    );
  }
}