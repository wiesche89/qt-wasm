# Qt 6.9.1 WebAssembly Base Image (Docker + Emscripten 3.1.70)

This repository provides a complete Docker-based toolchain for building **Qt 6.9.1 applications for WebAssembly (WASM)** using **Emscripten 3.1.70**.

The Dockerfile builds Qt **from source**, including:

- A **native Linux host build** (required for tools such as `qmake6`, `qmlcachegen`, `qsb`, etc.)
- A **full WebAssembly Qt toolchain** (`qtbase`, `qtdeclarative`, `qtshadertools`, `qtcharts`)

The final result is a **reusable multi-architecture Docker image** that can build any Qt application into WASM directly inside Docker.

## Features

- Fully automated Qt 6.9.1 source build  
- Host + WASM build toolchains  
- Qt Quick, Controls 2, Charts, ShaderTools included  
- Compatible with AMD64 + ARM64  
- Ready-to-use WASM build environment

## Build Stages

### Stage 1 – Host & WASM Qt Build
Builds Qt twice:
- Native Linux Qt under `/opt/qt-host`
- WASM Qt under `/opt/qt-wasm`

### Stage 2 – Final WASM Development Image
Copies host + wasm builds into a clean Emscripten image.

Environment is preconfigured:
```
QMAKESPEC=wasm-emscripten
QT_QPA_PLATFORM=wasm
PATH=/opt/qt-wasm/bin:/opt/qt-host/bin:$PATH
```

## Usage Example (qmake)

```
FROM wiesche89/qt6-wasm:6.9.1-emsdk3.1.70
WORKDIR /src
COPY . .
RUN qmake6 myproject.pro && make -j$(nproc)
```

## Usage Example (CMake)

```
FROM wiesche89/qt6-wasm:6.9.1-emsdk3.1.70
WORKDIR /src
COPY . .
RUN emcmake cmake . -G Ninja && ninja
```

## Multi‑Arch Build Example

```
docker buildx build   --platform linux/amd64,linux/arm64   -t wiesche89/qt6-wasm:6.9.1-emsdk3.1.70   --push   .
```

