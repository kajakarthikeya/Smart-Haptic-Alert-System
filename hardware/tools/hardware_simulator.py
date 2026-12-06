"""
Smart Haptic Alert System — Virtual Hardware & BLE Simulator
Allows testing haptic packet serialization and reception in software without physical hardware.
"""

import sys
import time
from pathlib import Path

# Add project root to sys.path
sys.path.insert(0, str(Path(__file__).resolve().parent.parent.parent))

from hardware.bluetooth.protocol import HapticPacketSerializer, HapticPattern
from app.context.config.mode_profiles import SoundPriority


class VirtualHapticWristband:
    """Simulates an ESP32 Wearable Device in software."""

    def __init__(self, device_name: str = "ESP32-Virtual-Haptic-Wristband"):
        self.device_name = device_name
        self.is_connected = False
        self.battery_level = 98
        self.received_packets = []

    def connect(self) -> bool:
        self.is_connected = True
        print(f"[{self.device_name}] Connected to Central Host (BLE 5.0 Decoupled Link).")
        return True

    def disconnect(self) -> None:
        self.is_connected = False
        print(f"[{self.device_name}] Disconnected from Central Host.")

    def receive_packet(self, packet_bytes: bytes) -> dict:
        """Parses incoming serialized BLE packet and simulates physical haptic motor vibration."""
        if not self.is_connected:
            raise RuntimeError("Cannot receive packet: Wearable device is not connected.")

        packet = HapticPacketSerializer.decode(packet_bytes)
        pattern = HapticPattern(packet.pattern)

        print(f"\n[{self.device_name}] [HAPTIC] HAPTIC EVENT RECEIVED:")
        print(f"  * Raw Packet  : {packet_bytes.hex()}")
        print(f"  * Alert Hash  : {packet.alert_id_hash}")
        print(f"  * Priority    : Level {packet.priority}")
        print(f"  * Pattern Name: {pattern.name} (ID: {pattern.value})")
        print(f"  * Duration    : {packet.duration_ms} ms")
        print(f"  * Motor Wave  : {'[===] ' * pattern.value}")


        record = {
            "timestamp": time.time(),
            "priority": packet.priority,
            "pattern": pattern.name,
            "duration_ms": packet.duration_ms,
        }
        self.received_packets.append(record)
        return record


def run_demo():
    print("=" * 60)
    print("  Virtual Hardware & Haptic Motor Loopback Simulator  ")
    print("=" * 60)

    wristband = VirtualHapticWristband()
    wristband.connect()

    test_cases = [
        ("alert-001", SoundPriority.CRITICAL, "Fire Alarm (Critical)"),
        ("alert-002", SoundPriority.HIGH, "Ambulance / Car Horn (High)"),
        ("alert-003", SoundPriority.MEDIUM, "Doorbell / Dog Bark (Medium)"),
        ("alert-004", SoundPriority.LOW, "Ambient Low (Low)"),
    ]

    for alert_id, priority, label in test_cases:
        print(f"\n--- Simulating Alert: {label} ---")
        packet = HapticPacketSerializer.encode(alert_id=alert_id, priority=priority)
        wristband.receive_packet(packet)
        time.sleep(0.1)

    print("\n[OK] All virtual haptic patterns simulated with 0ms delay.")
    wristband.disconnect()


if __name__ == "__main__":
    run_demo()
