# Support

Thank you for using and contributing to the **Smart Irrigation System**!

## Getting Help

1. **Read the documentation first**:
   - [README.md](README.md) — Setup, wiring diagrams, Demo Mode, Firebase configuration, and troubleshooting.
   - [WARP.md](WARP.md) — Development commands and architecture overview.
   - [SECURITY.md](SECURITY.md) — Security configuration and vulnerability reporting.
2. **Try Demonstration Mode**:
   - Launch the Flutter app without hardware or Firebase credentials to verify the UI and test simulated irrigation scenarios before debugging physical wiring.
3. **Search existing issues**:
   - Check open and closed issues at https://github.com/laxmanbirajdar/smart-irrigation-system/issues before filing a duplicate.
4. **Open a GitHub Issue**:
   - Use the **Bug Report** template for crashes, firmware issues, or analyzer/test failures.
   - Use the **Feature Request** template for hardware integrations, UI improvements, or new protocols.

## Hardware & Safety Disclaimer

Physical testing with relays, water pumps, and AC/DC power supplies carries electrical and flooding risks. Always verify relay polarity (`RELAY_ACTIVE_LOW`), fuse pump power lines appropriately, and validate logic in Demonstration Mode or low-voltage LED bench setups before connecting pumps.
