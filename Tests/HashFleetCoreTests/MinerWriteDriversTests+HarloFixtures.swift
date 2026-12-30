import Foundation

extension MinerWriteDriversTests {
    static let sampleHarloInfoJSON = Data(#"""
    {
      "firmware": "Harlo-OS-V2",
      "firmware_version": "0.2.101",
      "fleet_api_version": 1,
      "macAddr": "02:11:22:33:44:55",
      "profile": {
        "id": "harlo-b30",
        "name": "Harlo B30",
        "algorithm": "sha256d",
        "asic_count": 6,
        "frequency_min_mhz": 400,
        "frequency_max_mhz": 800,
        "stock_frequency_mhz": 550,
        "core_min_mv": 1100,
        "core_max_mv": 1350,
        "stock_core_mv": 1200,
        "fan_channels": 2
      }
    }
    """#.utf8)

    static let sampleHarloTelemetryJSON = Data(#"""
    {
      "miner_name": "harlo-b30-rack",
      "firmware_version": "0.2.101",
      "hashrate_ghs": 30250.0,
      "device_power_w": 432.5,
      "asic_temp_c": 57.5,
      "vr_temp_c": 63.0,
      "target_frequency_mhz": 600,
      "active_pll_mhz": 598.5,
      "target_core_mv": 1210,
      "core_voltage_mv": 1205,
      "input_voltage_v": 12.15,
      "asic_regulator_input_current_a": 35.6,
      "uptime_seconds": 86400,
      "asic_paused": false,
      "internal_heap_free_bytes": 184320,
      "best_share_session": 250000000,
      "best_share_all_time": 1250000000,
      "pool_difficulty": 4096,
      "pool_latency_ms": 24.5,
      "fans": [
        {"channel": 1, "mode": "auto", "percent": 68, "manual_percent": 70, "rpm": 4300, "target_c": 58, "sensor": "asic"},
        {"channel": 2, "mode": "auto", "percent": 64, "manual_percent": 70, "rpm": 4100, "target_c": 58, "sensor": "asic"}
      ],
      "pools": [
        {
          "slot": 1,
          "host": "us-east.harlolabs.com",
          "port": 8888,
          "user": "bitcoincash:qpztest.b30",
          "connected": true,
          "active_endpoint": "primary",
          "accepted_shares": 512,
          "rejected_shares": 3,
          "blocks_mined": 0,
          "latency_ms": 24.5
        }
      ]
    }
    """#.utf8)
}
