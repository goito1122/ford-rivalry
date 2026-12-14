# Ford: Rivalry Unleashed 🏁🔥

Juego de carreras arcade 3D construido con **Godot 4.7.2** (`GL Compatibility` / **WebGL 2** / **OpenGL 3.3**) y **Blender 2.93 LTS**, jugable tanto en **PC (Windows)** como **directamente en el navegador web (HTML5 + WebAssembly en Vercel)**.

![Sunset Canyon AAA](docs/screenshots/sunset_canyon_start.png)

## ✨ Características Principales
- **Flujo completo de juego:** Intro cinemática en video (`Ogg Theora`), portada interactiva, sistema de **Inicio de Sesión / Registro** con perfiles guardados localmente (`RACER_FORD / 1234` incluido), **Garaje interactivo** con mejoras (`PR`), pintura 3D en tiempo real (`7 colores`) y selector de modos y circuitos.
- **3 Vehículos Ford Jugables (4 ruedas independientes + físicas por superficie):**
  - **Ford Mustang Dark Horse** — V8 5.0L Coyote • Velocidad punta en asfalto.
  - **2024 Ford F-150 Raptor R** — V8 5.2L Supercharged • Rey del off-road y atajos.
  - **2024 Ford Territory Sport** — SUV Turbo Sport • Gran estabilidad en curvas y grava.
- **2 Circuitos 3D AAA Seleccionables desde el Garaje:**
  - **Sunset Canyon Circuit (`1.34 km`)** — Asfalto PBR, túnel de roca estratificada, pórticos `FORD / NITRO ZONE`, curvas peraltadas con señales iluminadas y atajo de tierra.
  - **Neon Harbor Speedway (`1.35 km`)** — Circuito nocturno costero con asfalto húmedo PBR, puente colgante iluminado sobre la bahía, rascacielos neón, túnel de cristal y atajo de arena.
- **3 Modos de Carrera:** Clásico (3 vueltas), Supervivencia (daño permanente) y Contrarreloj (checkpoints + bonus por atajo).
- **Física anti-caída y telemetría 4 ruedas en vivo** (`ASFALTO`, `GRAVA`, `TIERRA`) con audio V8 procedural y optimización para GPU ligeras (`NVIDIA GT 610` / `WebGL 2`).

| Neon Harbor Speedway (Nocturno) | 2024 Ford F-150 Raptor R | 2024 Ford Territory |
| :---: | :---: | :---: |
| ![Neon Harbor](docs/screenshots/neon_harbor_aerial.png) | ![Raptor R](docs/screenshots/raptor_front.png) | ![Territory](docs/screenshots/territory_front.png) |

## 🎮 Controles
| Tecla | Acción |
| :--- | :--- |
| **`W` / `S`** o **Flechas ↑/↓** | Acelerar / Frenar y Reversa |
| **`A` / `D`** o **Flechas ←/→** | Dirección progresiva |
| **`Espacio`** | Freno de mano / Derrape (`Drift`) |
| **`Shift`** | Activar **NITRO** |
| **`C`** | Cambiar cámara (3ra Persona / Lejana / Capó) |
| **`R`** | Reaparecer en último checkpoint |
| **`M`** | Volver al Garaje |
| **`F1`** | Cambiar perfil de FPS (`40 / 60 / 30`) |

> **Cuenta demo lista para jugar:** Usuario `RACER_FORD` • Contraseña `1234` (o crea tu propia cuenta en la pantalla de inicio).

## 🚀 Despliegue en Vercel (1 clic)
Este repositorio ya incluye la exportación Web lista en [`web/`](web/) y la configuración [`vercel.json`](vercel.json) con encabezados `COOP/COEP` y MIME `application/wasm`:
1. Sube este repositorio a **GitHub**.
2. En [vercel.com](https://vercel.com) → **Add New Project** → importa tu repositorio.
3. Deja Framework Preset en **Other** (`vercel.json` detecta automáticamente `outputDirectory: "web"`).
4. Haz clic en **Deploy** y ¡a correr directo desde el navegador!

## 🖥️ Ejecutar Localmente
### En Navegador Web (Local)
```bash
python scripts/serve_web.py 8088
# Abre http://localhost:8088 en Chrome / Edge / Firefox
```

### En Godot 4.7.2 (Escritorio)
```bash
godot --rendering-driver opengl3 --path .
```

## 📜 Créditos de Modelos 3D (Creative Commons — Sketchfab)
- **2024 Ford F-150 Raptor R**: modelo base de Sketchfab adaptado, reducido de polígonos y dividido en ruedas independientes bajo licencia **CC BY-NC-SA**.
- **2024 Ford Territory**: modelo base de Sketchfab adaptado, reducido de polígonos y dividido en ruedas independientes bajo licencia **CC BY**.
