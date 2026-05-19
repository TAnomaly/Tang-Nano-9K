# FPGA Tang Nano 9K — Learning Journey

Sipeed Tang Nano 9K (Gowin GW1NR-9C) ile FPGA öğrenme projeleri. Verilog HDL kullanarak temel sayısal tasarım örnekleri.

## Donanım

| Özellik | Değer |
|---------|-------|
| FPGA | Gowin GW1NR-LV9QN88PC6/I5 |
| Logic Cells | 8,640 LUT4 |
| Block RAM | 468 Kbit |
| SDRAM | 32 Mbit (gömülü) |
| Onboard clock | 27 MHz crystal (pin 52) |
| LEDs | 6 adet (active-low) — pin 10, 11, 13, 14, 15, 16 |
| Buttons | 2 adet (active-low) — S1: pin 4, S2: pin 3 |
| USB Bridge | FT2232 (JTAG + UART) |

## Proje Yapısı

```
.
├── src/
│   ├── blink.v               # Verilog kaynak (LED blink + chase)
│   └── fpga_project.cst      # Pin constraints
├── fpga_project.gprj         # Gowin proje dosyası
├── .gitignore
└── README.md
```

## Mevcut Tasarım

**`src/blink.v`** — 27 bit free-running counter:
- **LED0**: 2.5 saniye ON / 2.5 saniye OFF (yavaş blink)
- **LED1-LED4**: chase pattern, her LED ~0.62 saniye yanar sırayla
- Buton girişleri sonraki adımda eklenecek (debounce + edge detect)

## Toolchain Kurulumu (Linux)

### Gowin EDA

Sipeed/Gowin sitesinden Gowin EDA indir ve `/home/$USER/gowin/` altına kur.

### Bilinen Linux Sorunları ve Çözümleri

**1. Programmer başlamıyor — Qt xcb plugin hatası:**

```
This application failed to start because it could not find or load the Qt platform plugin "xcb".
```

Gowin'in eski `libz.so.1`'ini sistemin yeni libz ile değiştir:

```bash
mv ~/gowin/Programmer/bin/libz.so.1 ~/gowin/Programmer/bin/libz.so.1.gowin_backup
```

**2. Programmer cable bulamıyor (`cable failed open via the channel`):**

Linux kernel'in `ftdi_sio` driver'ı JTAG kanalını kapıyor. Kalıcı çözüm — udev rule:

```bash
sudo tee /etc/udev/rules.d/99-tang-nano.rules > /dev/null <<'EOF'
ACTION=="add", ATTR{idVendor}=="0403", ATTR{idProduct}=="6010", MODE="0666", GROUP="plugdev"
SUBSYSTEM=="usb", ACTION=="add", ATTR{idVendor}=="0403", ATTR{idProduct}=="6010", ATTR{bInterfaceNumber}=="00", RUN+="/bin/sh -c 'echo -n $kernel > /sys/bus/usb/drivers/ftdi_sio/unbind 2>/dev/null || true'"
EOF
sudo udevadm control --reload-rules
sudo udevadm trigger
```

Geçici çözüm (her seferinde):

```bash
sudo rmmod ftdi_sio usbserial
```

**3. Bank 3 VCCIO çakışması:**

```
ERROR (CT1136): Bank 3 vccio(1.8) is locked by other constraint or embedded port, conflicting BANK_VCCIO set by 'led0_obuf' : IO_TYPE = LVCMOS33
```

Bank 3'teki LED/buton pinlerinde `IO_TYPE=LVCMOS18` kullan (active-low için fonksiyonel sorun yok), ya da Gowin IDE → Project → Configuration üzerinden Bank 3 VCCIO = 3.3V ayarla.

## Build ve Programlama

1. Gowin IDE'de `fpga_project.gprj` aç.
2. **Process** panelinde sırayla:
   - **Synthesize** çift tık
   - **Place & Route** çift tık
   - **Program Device** çift tık
3. Programmer'da:
   - Cable: `Gowin USB Cable (FT2CH)`, Port A
   - Access Mode: **Embedded Flash Mode** (kalıcı)
   - Operation: **embFlash Erase, Program**
   - File: `impl/pnr/fpga_project.fs`
4. Yeşil ▶ ile programla.

## Yol Haritası

- [x] LED blink (1 Hz tek LED)
- [x] LED chase (5 LED sırayla)
- [ ] Buton debounce + speed control
- [ ] UART echo (PC ↔ FPGA seri haberleşme)
- [ ] PWM ile LED dimmer
- [ ] FSM tabanlı trafik ışığı
- [ ] VGA çıkışı
- [ ] RISC-V soft core (PicoRV32)

## Amaç

Savunma sanayi / uzay / yüksek güvenilirlikli sistemler hedefli FPGA tasarım becerisi geliştirme. SystemVerilog ve VHDL temelleri, formal verification, timing analizi, CDC (clock domain crossing), pipelining konularını öğrenme.

## Lisans

MIT
