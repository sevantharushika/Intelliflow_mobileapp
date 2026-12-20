# IntelliFlow – Smart IV Monitoring Mobile Application

<p align="center">
  <strong>An IoT-based Smart Intravenous (IV) Fluid Monitoring System</strong>
  <br>
  Enhancing patient monitoring through mobile application technology and connected hardware.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-02569B?style=for-the-badge&logo=flutter&logoColor=white" alt="Flutter">
  <img src="https://img.shields.io/badge/Dart-0175C2?style=for-the-badge&logo=dart&logoColor=white" alt="Dart">
  <img src="https://img.shields.io/badge/Firebase-FFCA28?style=for-the-badge&logo=firebase&logoColor=black" alt="Firebase">
  <img src="https://img.shields.io/badge/IoT-Enabled-2EA44F?style=for-the-badge" alt="IoT">
</p>

---

## Overview

**IntelliFlow** is a Flutter-based mobile application developed as part of a Smart IV Fluid Monitoring System. The project aims to improve the monitoring of intravenous (IV) fluid administration by providing a mobile interface for viewing fluid-related information and monitoring patient IV status.

The application is designed to work alongside an IoT-based monitoring concept, combining mobile application development, embedded systems and cloud-based data management.

The project explores how connected technologies can support more efficient IV fluid monitoring and provide timely information to caregivers.

## Objectives

- Develop a user-friendly mobile interface for IV fluid monitoring.
- Support monitoring of IV fluid levels and flow-rate information.
- Explore real-time data communication between IoT hardware and a mobile application.
- Integrate cloud-based data management using Firebase.
- Explore monitoring notifications and alerts for relevant IV fluid conditions.

## Key Features

- **IV Monitoring Interface:** Mobile interface for viewing IV monitoring information.
- **Fluid Monitoring:** Designed to support monitoring of IV fluid levels.
- **Flow-Rate Tracking:** Support for displaying IV flow-rate information.
- **Monitoring Alerts:** Alert concepts for notifying users about relevant monitoring conditions.
- **Firebase Integration:** Firebase services for cloud-based data management and communication.
- **Data Visualization:** Flutter-based charting support for presenting monitoring data.

*Note: Features and integrations are subject to the current implementation stage of the project.*

## Technology Stack

| Technology | Purpose |
|---|---|
| Flutter | Cross-platform mobile application development |
| Dart | Application programming language |
| Firebase Core | Firebase initialization and integration |
| Firebase Realtime Database | Cloud-based data management |
| FL Chart | Data visualization |
| ESP32 | IoT hardware platform explored for the monitoring system |

## System Concept

The overall project explores an IoT-based monitoring architecture connecting embedded hardware with a mobile application.

```text
     IV Monitoring Sensors
              |
              v
       ESP32 Controller
              |
              v
       Cloud Communication
              |
              v
     Firebase Realtime DB
              |
              v
       Flutter Mobile App
              |
              v
      Monitoring Interface
```

The architecture represents the intended system concept. Actual hardware communication and individual integrations depend on the current implementation.

## Application Screenshots

<img width="311" height="677" alt="image" src="https://github.com/user-attachments/assets/aed9c8da-fe90-45c1-9d12-762d03310fef" />


Example:

<p align="center">
  <img src="assets/screenshots/home.png" width="250">
  <img src="assets/screenshots/monitoring.png" width="250">
</p>

-->

## Getting Started

Follow these instructions to run the Flutter application locally.

### Prerequisites

- Flutter SDK
- Dart SDK (compatible with the Flutter SDK)
- Android Studio or Visual Studio Code
- Android emulator or physical Android device
- Firebase project for Firebase-enabled functionality

### Installation

**1. Clone the repository**

```bash
git clone https://github.com/sevantharushika/Intelliflow_mobileapp.git
```

**2. Navigate to the project directory**

```bash
cd Intelliflow_mobileapp
```

**3. Install dependencies**

```bash
flutter pub get
```

**4. Configure Firebase**

Configure the application with your own Firebase project and platform-specific configuration files.

Ensure that Firebase Realtime Database is configured appropriately.

**5. Run the application**

```bash
flutter run
```

## Project Structure

```text
Intelliflow_mobileapp/
│
├── android/              # Android platform configuration
├── ios/                  # iOS platform configuration
├── assets/
│   ├── images/           # Application images
│   ├── videos/           # Introductory video assets
│   └── icon1.png         # Application icon
│
├── lib/                  # Main Flutter application source
│
├── test/                 # Application tests
├── web/                  # Web platform configuration
├── windows/              # Windows platform configuration
├── linux/                # Linux platform configuration
├── macos/                # macOS platform configuration
│
├── firebase.json         # Firebase project configuration
├── pubspec.yaml          # Flutter dependencies
└── README.md
```

## Project Focus

This project brings together several areas of engineering and software development:

- Mobile Application Development
- Internet of Things (IoT)
- Embedded Systems
- Cloud Database Integration
- Real-Time Monitoring
- Data Visualization

## Future Improvements

- Further integration with physical IV monitoring hardware.
- Enhanced real-time monitoring and data synchronization.
- Improved alert and notification mechanisms.
- Historical monitoring data and analytics.
- User authentication and role-based access.
- Additional testing and validation of monitoring functionality.

## Safety Disclaimer

IntelliFlow is an academic engineering project and prototype. It is not a certified medical device and should not be used as a replacement for professional medical supervision or clinically approved IV monitoring equipment.

## Developer

**Sevan Fernando**

Undergraduate – B.Sc. (Hons) in Electrical and Electronic Engineering  
University of Sri Jayewardenepura, Sri Lanka

**Areas of Interest:** Embedded Systems | IoT | Electronics | Mobile Application Development

- GitHub: [@sevantharushika](https://github.com/sevantharushika)
- LinkedIn: [Sevan Fernando](https://www.linkedin.com/in/sevan-fernando-6985a9358/)

---

<p align="center">
  <strong>IntelliFlow – Connecting Embedded Systems with Smart Healthcare Monitoring.</strong>
</p>
