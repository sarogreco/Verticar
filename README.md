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

<p align="center">
  <img src="docs/screenshot.jpg" width="360" alt="iPad in portrait, used as a Mac display with Verticar">
</p>

<p align="center"><a href="#italiano">🇮🇹 Italiano più sotto</a></p>

---

## Why

Sidecar only works in landscape, and macOS has no option to rotate it. Verticar gives you a real portrait display on your iPad: perfect for code, documents, chats and long web pages.

## Status

Verticar is an early release, tested on **one setup**: an Apple silicon Mac on macOS 27, with one iPad and one external monitor.

- The 1.1.1 download was tested there as a renamed, re-signed copy with identical code: portrait mode, permissions, touch, scrolling, window rescue and quitting. The Gatekeeper first-launch prompt and Pencil input on that build are untested.
- macOS 14+ and Intel Macs: it compiles for them, but has **never been run** on them.
- Other iPad models: untested.
- USB versus wireless Sidecar: not tested separately.

Reports from other setups are very welcome.

## Features

- **Remembers the orientation of each iPad** on launch, wake and Sidecar reconnection. Choose Portrait or Landscape from the menu, reopen the app or press **Ctrl+Option+V** to switch. **Portrait on Launch** sets the default for iPads without a saved choice.
- **Retina resolution, sized from your iPad's Sidecar screen**, with four presets (Larger Text, Default, More Space, Most Space).
- **Touch and Apple Pencil (beta)** – input on the iPad is sent to the portrait display. Pencil pressure is untested.
- **Remembers your display arrangement**, separately for portrait and landscape.
- **Window rescue** – with Accessibility permission, windows that land on the hidden landscape Sidecar screen are moved to the portrait display. Windows that don't support Accessibility can't be moved.
- **Automatic retry (experimental)** – if the portrait display disappears, the app tries to recreate it up to three times. Recovery has not been verified in real use.
- Rotate 180°, choose the side of the Mac, open at login.
- **Rotation Lock reminder** – for a few seconds after portrait mode starts, the iPad shows how to set Rotation Lock. It can be turned off from the menu.
- Menu in English or Italian, following the first preferred language in macOS.

## Install

### Download

1. Download the zip from the [latest release](https://github.com/sarogreco/Verticar/releases/latest) and unzip it.
2. Move **Verticar.app** to Applications.
3. Open it. macOS will block it, because the app is **not notarized by Apple**. If you trust it, go to **System Settings › Privacy & Security** and click **Open Anyway**. If you'd rather not, build it from source.

### Build from source

Requires the Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/sarogreco/Verticar.git
cd Verticar
./app/build.sh
mv Verticar.app /Applications/
```

The build script signs with your "Apple Development" certificate if you have one, so permissions survive rebuilds. That signature contains the email of your Apple Account: don't share such a build. To make one for sharing, use `./app/release.sh`, which signs ad-hoc.

## Usage

1. Connect the iPad with Sidecar (same Apple Account as the Mac) and unlock it.
2. Open **Verticar** from Applications. The first time, grant the permissions below and reopen it.
3. On the iPad, turn on **Rotation Lock while holding it in landscape**, then physically turn it to portrait. You can open Verticar before or after this step.

   This step can't be automated: the Mac is not told how the iPad is held. Without Rotation Lock, iPadOS straightens Sidecar's landscape picture, so the portrait display appears sideways.
4. If the picture is upside down, choose **Rotate 180°** from the menu bar icon.
5. Arrange the displays as you like in System Settings › Displays: Verticar remembers it.

## Permissions

- **Screen & System Audio Recording** (required) – used to draw the portrait display on the iPad.
- **Accessibility** (optional) – needed for Touch/Pencil input and for moving windows off the hidden screen. macOS only prompts for it when you turn on Touch, otherwise add Verticar manually.

Downloaded releases and builds without a certificate are signed ad-hoc, so macOS forgets the permissions after every update. To reset them before granting again:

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

### Stato

È una prima versione, provata su **una sola configurazione**: Mac Apple silicon con macOS 27, un iPad e un monitor esterno. Per macOS 14+ e Intel compila, ma **non è mai stata avviata** su quei sistemi. Il binario 1.1.1 è stato provato su questa configurazione con una copia rinominata e rifirmata, con codice identico: verticale, permessi, tocco, scorrimento, recupero finestre e uscita. Pencil su quel binario e blocco di Gatekeeper non sono stati provati. Altri modelli di iPad non sono stati provati, e USB e senza fili non sono stati provati separatamente.

### Cosa fa

- **Ricorda l'orientamento di ogni iPad** all'avvio, al risveglio e alla riconnessione di Sidecar. Per cambiarlo usa il menu, riapri l'app o premi **Ctrl+Opzione+V**. **Verticale all'avvio** imposta il valore predefinito per gli iPad senza una scelta salvata.
- **Risoluzione Retina** ricavata dallo schermo Sidecar, con quattro preimpostazioni.
- **Touch e Apple Pencil (beta).** La pressione della Pencil non è stata provata.
- **Ricorda la disposizione degli schermi**, in verticale e in orizzontale.
- **Recupero delle finestre** dallo schermo Sidecar nascosto, con il permesso Accessibilità e per le app che lo supportano.
- **Nuovo tentativo automatico (sperimentale)** se lo schermo verticale sparisce: non verificato nell'uso reale.
- **Menu in italiano o inglese**, secondo la prima lingua preferita di macOS.
- **Promemoria del blocco rotazione:** per qualche secondo all'avvio del verticale l'iPad mostra come attivarlo. Si può spegnere dal menu.

### Installazione

1. Scarica lo zip dall'[ultima release](https://github.com/sarogreco/Verticar/releases/latest) ed estrailo.
2. Sposta **Verticar.app** in Applicazioni.
3. Aprila. macOS la bloccherà, perché **non è notarizzata da Apple**. Se ti fidi, vai in **Impostazioni di Sistema › Privacy e sicurezza** e clicca **Apri comunque**.

Oppure compilala, con i Command Line Tools di Xcode (`xcode-select --install`):

```bash
git clone https://github.com/sarogreco/Verticar.git
cd Verticar
./app/build.sh
mv Verticar.app /Applications/
```

### Uso

1. Collega l'iPad con Sidecar (stesso Apple Account del Mac) e sbloccalo.
2. Apri **Verticar** da Applicazioni. La prima volta concedi i permessi **Registrazione schermo** (obbligatorio) e **Accessibilità** (per touch, Pencil e recupero delle finestre), poi riaprila.
3. Sull'iPad attiva il **blocco della rotazione tenendolo in orizzontale**, poi giralo in verticale. Puoi aprire Verticar prima o dopo.

   Questo passaggio non si può automatizzare: il Mac non sa come è tenuto l'iPad. Senza blocco, iPadOS raddrizza l'immagine orizzontale di Sidecar e lo schermo verticale appare coricato.
4. Sistema gli schermi in Impostazioni di Sistema › Schermi: Verticar se lo ricorda.

### Limiti

Usa **API private di Apple**: un aggiornamento di macOS potrebbe romperla, e non può essere pubblicata sul Mac App Store.

### Supporto

Se Verticar ti è utile, puoi [**offrirmi un caffè ☕**](https://buymeacoffee.com/sarogreco). Grazie!
