# Phase 01 Summary: Hardware & Cloud Ingestion Foundation

Status: Complete (`v1.0.0+1` – `v1.5.17+35`)

## Scope Delivered
- ESP32 smart cane dual-core firmware (`firmware/esp32_smart_cane/sketch/sketch.ino`, `config.h`) with `HC-SR04`, `FC-37`, `NEO-6M`, `PBS-11B`, `SFM-27`, and haptic coin motor support over TLS (`WiFiClientSecure`).
- Dual backend telemetry ingestion: Cloud Functions HMAC-SHA256 gateway (`functions/index.js`, `geofence_and_hmac.js`) and Spark-plan per-device Firebase Auth REST (`/authRequests`).
- Fail-closed Firestore RBAC (`firestore.rules`) and query/TTL indexes (`firestore.indexes.json`).
