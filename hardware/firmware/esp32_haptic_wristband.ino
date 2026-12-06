/*
 * Smart Haptic Alert System - ESP32 Wearable Firmware
 * Target: ESP32-WROOM-32 / ESP32-C3 / ESP32-S3
 * Driver: DRV2605L Haptic Driver via I2C (or GPIO PWM Vibration Actuator)
 *
 * This firmware implements the BLE Peripheral GATT Server that receives
 * serialized haptic alert packets from the Smart Haptic Alert System.
 */

#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>
#include <Wire.h>

// BLE UUID Definitions (matching Smart Haptic Alert System protocol)
#define SERVICE_UUID        "4fafc201-1fb5-459e-8fcc-c5c9c331914b"
#define CHARACTERISTIC_UUID "beb5483e-36e1-4688-b7f5-ea07361b26a8"

// Hardware Pin Configuration
#define VIBRATION_PIN       25   // PWM Pin for direct ERM/LRA vibration motor
#define STATUS_LED_PIN       2   // Blue connection indicator LED
#define I2C_SDA             21   // SDA for DRV2605L Haptic Driver
#define I2C_SCL             22   // SCL for DRV2605L Haptic Driver

// Haptic Priority Enums (matching protocol.py)
enum SoundPriority {
    PRIORITY_LOW = 1,
    PRIORITY_MEDIUM = 2,
    PRIORITY_HIGH = 3
};

BLEServer* pServer = NULL;
BLECharacteristic* pCharacteristic = NULL;
bool deviceConnected = false;
bool oldDeviceConnected = false;

// Trigger Haptic Vibration Pattern
void triggerHapticPattern(uint8_t priority) {
    Serial.printf("[HAPTIC] Triggering vibration for Priority Level: %d\n", priority);
    
    switch (priority) {
        case PRIORITY_HIGH:
            // High Priority: 3 strong distinct pulses (Emergency / Fire Alarm / Siren)
            for (int i = 0; i < 3; i++) {
                digitalWrite(VIBRATION_PIN, HIGH);
                digitalWrite(STATUS_LED_PIN, HIGH);
                delay(250);
                digitalWrite(VIBRATION_PIN, LOW);
                digitalWrite(STATUS_LED_PIN, LOW);
                delay(120);
            }
            break;
            
        case PRIORITY_MEDIUM:
            // Medium Priority: 2 moderate pulses (Car Horn / Doorbell)
            for (int i = 0; i < 2; i++) {
                digitalWrite(VIBRATION_PIN, HIGH);
                digitalWrite(STATUS_LED_PIN, HIGH);
                delay(160);
                digitalWrite(VIBRATION_PIN, LOW);
                digitalWrite(STATUS_LED_PIN, LOW);
                delay(100);
            }
            break;
            
        case PRIORITY_LOW:
        default:
            // Low Priority: 1 gentle pulse (Dog Bark / Minor ambient)
            digitalWrite(VIBRATION_PIN, HIGH);
            digitalWrite(STATUS_LED_PIN, HIGH);
            delay(120);
            digitalWrite(VIBRATION_PIN, LOW);
            digitalWrite(STATUS_LED_PIN, LOW);
            break;
    }
}

// BLE Characteristic Callbacks for receiving alert packets
class AlertCallbacks: public BLECharacteristicCallbacks {
    void onWrite(BLECharacteristic *pCharacteristic) {
        std::string value = pCharacteristic->getValue();
        if (value.length() > 0) {
            Serial.printf("[BLE] Received packet of length: %d bytes\n", value.length());
            
            // First byte represents priority level
            uint8_t priority = (uint8_t)value[0];
            triggerHapticPattern(priority);
        }
    }
};

// BLE Server Connection Callbacks
class ServerCallbacks: public BLEServerCallbacks {
    void onConnect(BLEServer* pServer) {
        deviceConnected = true;
        digitalWrite(STATUS_LED_PIN, HIGH);
        Serial.println("[BLE] Central client connected successfully.");
    }

    void onDisconnect(BLEServer* pServer) {
        deviceConnected = false;
        digitalWrite(STATUS_LED_PIN, LOW);
        Serial.println("[BLE] Client disconnected. Restarting advertising...");
    }
};

void setup() {
    Serial.begin(115200);
    Serial.println("=================================================");
    Serial.println("  Smart Haptic Alert System - ESP32 Firmware     ");
    Serial.println("=================================================");

    pinMode(VIBRATION_PIN, OUTPUT);
    pinMode(STATUS_LED_PIN, OUTPUT);
    digitalWrite(VIBRATION_PIN, LOW);
    digitalWrite(STATUS_LED_PIN, LOW);

    // Initialize BLE
    BLEDevice::init("ESP32-Haptic-Wristband");
    pServer = BLEDevice::createServer();
    pServer->setCallbacks(new ServerCallbacks());

    BLEService *pService = pServer->createService(SERVICE_UUID);
    pCharacteristic = pService->createCharacteristic(
        CHARACTERISTIC_UUID,
        BLECharacteristic::PROPERTY_READ |
        BLECharacteristic::PROPERTY_WRITE |
        BLECharacteristic::PROPERTY_NOTIFY
    );

    pCharacteristic->setCallbacks(new AlertCallbacks());
    pCharacteristic->addDescriptor(new BLE2902());

    pService->start();
    BLEAdvertising *pAdvertising = BLEDevice::getAdvertising();
    pAdvertising->addServiceUUID(SERVICE_UUID);
    pAdvertising->setScanResponse(true);
    pAdvertising->setMinPreferred(0x06);
    BLEDevice::startAdvertising();

    Serial.println("[BLE] Advertising started. Waiting for connections...");
}

void loop() {
    // Reconnecting logic if client disconnected
    if (!deviceConnected && oldDeviceConnected) {
        delay(500);
        pServer->startAdvertising();
        Serial.println("[BLE] Advertising restarted.");
        oldDeviceConnected = deviceConnected;
    }
    if (deviceConnected && !oldDeviceConnected) {
        oldDeviceConnected = deviceConnected;
    }
    delay(50);
}
