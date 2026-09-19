import 'package:flutter/material.dart';
import 'package:firebase_database/firebase_database.dart';

class AddDeviceScreen extends StatefulWidget {
  const AddDeviceScreen({super.key});

  @override
 State<AddDeviceScreen> createState() => _AddDeviceScreenState();
}

class _AddDeviceScreenState extends State<AddDeviceScreen> {
  final TextEditingController deviceController = TextEditingController();
  final TextEditingController wardController = TextEditingController();
  final TextEditingController bedController = TextEditingController();

  @override
  void dispose() {
    deviceController.dispose();
    wardController.dispose();
    bedController.dispose();
    super.dispose();
  }

  Future<void> registerDevice() async {
    if (deviceController.text.trim().isEmpty ||
        wardController.text.trim().isEmpty ||
        bedController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Please fill all required fields."),
        ),
      );
      return;
    }

    try {
      await FirebaseDatabase.instance
          .ref("devices")
          .child(deviceController.text.trim())
          .set({
        "ward": int.parse(wardController.text.trim()),
        "bed": int.parse(bedController.text.trim()),
        "status": "Active",
        "createdAt": DateTime.now().toIso8601String(),
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text("Device registered successfully!"),
          backgroundColor: Colors.green,
        ),
      );

      deviceController.clear();
      wardController.clear();
      bedController.clear();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text("Error: $e"),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Register Device"),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            TextField(
              controller: deviceController,
              decoration: const InputDecoration(
                labelText: "Device ID",
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.memory),
              ),
            ),

            const SizedBox(height: 20),

            TextField(
              controller: wardController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: "Ward Number",
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.local_hospital),
              ),
            ),

            const SizedBox(height: 20),

            TextField(
              controller: bedController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: "Bed Number",
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.bed),
              ),
            ),

            const SizedBox(height: 30),

            SizedBox(
              width: double.infinity,
              height: 55,
              child: ElevatedButton.icon(
                onPressed: registerDevice,
                icon: const Icon(Icons.add_circle_outline),
                label: const Text(
                  "Register Device",
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}