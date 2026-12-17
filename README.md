# AI Limits Hub — macOS Floating HUD & Menu Bar Monitor

Monitor nativo para **macOS 14+** (SwiftUI + AppKit, sin dependencias externas) que muestra **en tiempo real sobre tu pantalla** y en la **barra de menú** el consumo de límites, tokens y cuentas regresivas de reinicio de tus herramientas de IA.

## Servicios soportados

- **Google Antigravity**: Lee automáticamente tus sesiones locales en `~/.gemini/antigravity/brain` (`transcript.jsonl`), detectando prompts, pasos de agente, modelos (`Gemini 4 Neon`, `Carbon`, `Hydrogen`) y tokens (`Input`, `Output`, `Cache`), calculando la ventana activa de **5 horas** y el acumulado **semanal (7 días)** (además de cuotas compartidas Workspace `Team Standard` / `Team Premium`).
- **Claude & Claude Code**: Escanea sesiones reales en `~/.claude/projects/**/*.jsonl` (deduplicando mensajes en streaming y ponderando `Opus`, `Sonnet` y `Haiku`) con cálculo exacto del bloque de sesión de **5 horas** + límite **semanal**, botón rápido `+1` y calibración con `claude.ai/settings/usage`.
- **Cursor**: Lee en modo solo-lectura (`SQLITE_OPEN_READONLY`) la actividad local de Cursor (`~/.cursor/ai-tracking` y `state.vscdb`) y controla tu ciclo mensual según tu día de facturación (`Pro`, `Pro+`, `Ultra`, `Hobby`).
- **ChatGPT & Codex**: Lee sesiones locales de OpenAI Codex CLI (`~/.codex/sessions`) combinadas con seguimiento de ventana móvil de **3h / 5h** y cuota semanal para ChatGPT Web (`Plus`, `Pro`, `Team`, `Free`).
- **Google Gemini**: Lee sesiones de Gemini CLI (`~/.gemini/tmp`) combinadas con cuota diaria de 24h (`AI Pro`, `AI Ultra`, `AI Studio Free`, `Free`).

---

## Instalación y compilación rápida

Requisitos: macOS 14 (Sonoma) o superior con Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/Antonioorellana/ai-limits-hub.git
cd ai-limits-hub
chmod +x build-app.sh
./build-app.sh
open "AI Limits Hub.app"
```

Para instalarla en tu carpeta de Aplicaciones:

```bash
cp -R "AI Limits Hub.app" /Applications/
open "/Applications/AI Limits Hub.app"
```

> **Tip (Iniciar con macOS):** Ve a *Ajustes del Sistema → General → Ítems de inicio* y agrega `AI Limits Hub.app` para mantener el HUD activo al iniciar sesión.

---

## Modos de visualización en pantalla

1. **Píldora (`Pill`)**: Cápsula horizontal ultracompacta con anillos de progreso, porcentaje y cuenta regresiva corta.
2. **Compacto (`Compact`)**: Tarjetas flotantes con efecto cristal oscuro (*macOS HUD Vibrancy*), doble barra de cuota (ventana primaria + semanal/diaria), temporizador segundo a segundo, botones `-1` / `+1` y sincronización manual (`Sync %`).
3. **Detallado (`Detailed`)**: Añade telemetría de tokens (`In / Out / Cache`), chips de modelos activos y alertas predictivas de ritmo (*Pace Warning* cuando proyecta que agotarás la cuota antes del reinicio).
4. **Modo Fantasma (`Click-Through`)**: Pulsa el icono de mano/candado para que los clics del mouse **atraviesen el HUD** sin interferir con tus ventanas debajo. Para desactivarlo al instante:
   - Pulsa **dos veces rápido `⌥ Option`** (`⌥ + ⌥`) desde cualquier app.
   - O **mantén presionado `⌥ Option`** y haz clic en el aviso amarillo o el candado del propio HUD.
   - O desbloquéalo desde el icono de **AI Limits Hub** en la barra de menú (`--unlock` por terminal también disponible).

---

## Diagnóstico JSON por terminal

También puedes consultar la telemetría detectada en formato JSON desde terminal o scripts (por ejemplo, para integrarlo en `sketchybar`, `Raycast` o `tmux`):

```bash
"./AI Limits Hub.app/Contents/MacOS/AILimitsHub" --dump-json
```

## Licencia

Distribuido bajo la licencia [MIT](LICENSE).
