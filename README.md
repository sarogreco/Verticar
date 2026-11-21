<p align="center">
  <img src="docs/icon.png" width="160" alt="Verticar icon">
</p>

<h1 align="center">Verticar</h1>

<p align="center">
  Use your iPad as a <b>vertical (portrait) second display</b> on your Mac, over Sidecar.<br>
  A tiny, free, open-source menu bar app.
</p>

<p align="center">
  <a href="https://buymeacoffee.com/sarogreco"><img src="https://img.shields.io/badge/Buy%20me%20a%20coffee-☕-FFDD00?style=for-the-badge&logo=buymeacoffee&logoColor=black" alt="Buy me a coffee"></a>
</p>

<p align="center"><a href="#italiano">🇮🇹 Italiano più sotto</a></p>

---

## Why

Sidecar only works in landscape, and macOS has no option to rotate it. Verticar gives you a real portrait display on your iPad: perfect for code, documents, chats and long web pages.

## Features

- **One-click portrait mode** – open the app and your iPad becomes a vertical display. Open it again (or press **Ctrl+Option+V**) to switch back to landscape.
- **Retina resolution, automatically sized for your iPad**, with four presets (Larger Text, Default, More Space, Most Space).
- **Touch and Apple Pencil (beta)** – taps, drags, two-finger scrolling and Pencil input on the iPad are sent to the portrait display.
- **Remembers your display arrangement** – separately for portrait and landscape, and for each set of connected monitors.
- **No lost windows** – any window that lands on the hidden landscape Sidecar screen is moved onto the portrait display within a second.
- **Self-healing** – if Sidecar reconfigures itself, the portrait display is recreated automatically.
- Rotate 180°, choose which side of the Mac the iPad sits on, start at login.

## Requirements

- macOS 14 or later (developed and tested on macOS 27)
- An iPad that supports Sidecar, signed in with the same Apple Account as the Mac
- Xcode Command Line Tools to build (`xcode-select --install`)

## Build and install

```bash
git clone https://github.com/sarogreco/Verticar.git
cd Verticar
./app/build.sh
mv Verticar.app /Applications/
```

The build script signs the app with your "Apple Development" certificate if you have one (so macOS keeps the permissions across rebuilds), otherwise with an ad-hoc signature.

## Usage

1. Connect the iPad (USB or wireless Sidecar) and unlock it.
2. Open **Verticar** from Applications. The first time, grant the permissions below and reopen it.
3. On the iPad, turn on **Rotation Lock while holding it in landscape**, then physically turn it to portrait.
4. If the picture is upside down, choose **Rotate 180°** from the menu bar icon.
5. Arrange the displays as you like in System Settings › Displays: Verticar remembers it.

## Permissions

- **Screen & System Audio Recording** (required) – used to draw the portrait display on the iPad.
- **Accessibility** (optional) – needed for Touch/Pencil input and for moving windows off the hidden screen.

With an ad-hoc signature macOS forgets them after every rebuild. To reset:

```bash
tccutil reset ScreenCapture local.sidecarverticale
tccutil reset Accessibility local.sidecarverticale
```

## How it works

1. Connects the iPad through Sidecar (private `SidecarCore` framework).
2. Creates a portrait virtual display (private `CGVirtualDisplay` API).
3. Captures it with ScreenCaptureKit and draws it, rotated 90°, in a full-screen window on the iPad's landscape Sidecar screen.
4. Parks that landscape Sidecar screen corner-to-corner so the pointer can't wander into it, and forwards touch input back to the portrait display.

## Limitations

- It relies on **private Apple APIs**: a macOS update may break it, and it can't be distributed on the Mac App Store.
- Physically rotating the iPad is up to you: the Mac can't detect the iPad's orientation.
- Touch and Pencil support is a beta.

## Credits

Based on the idea and code of [drealdeal/ipad-vertical](https://github.com/drealdeal/ipad-vertical) by Doruk Yalcinsoy (MIT).

## Support

If Verticar is useful to you, you can [**buy me a coffee ☕**](https://buymeacoffee.com/sarogreco). Thank you!

## License

[MIT](LICENSE)

---

<a id="italiano"></a>

## 🇮🇹 Italiano

**Verticar** trasforma l'iPad in uno **schermo verticale** per il Mac, tramite Sidecar. È un'app gratuita e open source che vive nella barra dei menu.

### Cosa fa

- **Verticale con un clic:** apri l'app e l'iPad diventa uno schermo verticale. Riaprila, o premi **Ctrl+Opzione+V**, per tornare in orizzontale.
- **Risoluzione Retina** calcolata per il tuo iPad, con quattro preimpostazioni.
- **Touch e Apple Pencil (beta).**
- **Ricorda la disposizione degli schermi**, sia in verticale sia in orizzontale.
- **Nessuna finestra persa:** le finestre che finiscono sullo schermo Sidecar nascosto vengono spostate su quello verticale.
- **Ripristino automatico** se Sidecar si riconfigura.

### Installazione

```bash
git clone https://github.com/sarogreco/Verticar.git
cd Verticar
./app/build.sh
mv Verticar.app /Applications/
```

Servono i Command Line Tools di Xcode (`xcode-select --install`).

### Uso

1. Collega l'iPad (via USB o senza fili) e sbloccalo.
2. Apri **Verticar** da Applicazioni. La prima volta concedi i permessi **Registrazione schermo** (obbligatorio) e **Accessibilità** (per touch, Pencil e recupero delle finestre), poi riaprila.
3. Sull'iPad attiva il **blocco della rotazione tenendolo in orizzontale**, poi giralo in verticale.
4. Sistema gli schermi in Impostazioni di Sistema › Schermi: Verticar se lo ricorda.

### Limiti

Usa **API private di Apple**: un aggiornamento di macOS potrebbe romperla, e non può essere pubblicata sul Mac App Store.

### Supporto

Se Verticar ti è utile, puoi [**offrirmi un caffè ☕**](https://buymeacoffee.com/sarogreco). Grazie!
