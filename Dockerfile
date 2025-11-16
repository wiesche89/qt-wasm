# =========================
# Stage 1: Build Qt 6.9.1 (Host + WASM)
# =========================
FROM emscripten/emsdk:3.1.70 AS qt6-builder

ENV DEBIAN_FRONTEND=noninteractive
ENV QT_VERSION=6.9.1
ENV LC_ALL=C.UTF-8
ENV LANG=C.UTF-8

# Build dependencies for Qt
RUN apt-get update && apt-get install -y \
    build-essential \
    cmake \
    ninja-build \
    python3 \
    perl \
    git \
    wget \
    xz-utils \
    # --- Qt + OpenGL + X11 dependencies ---
    libgl1-mesa-dev \
    libglu1-mesa-dev \
    mesa-common-dev \
    libx11-dev \
    libxext-dev \
    libxrender-dev \
    libxkbcommon-dev \
    libxkbcommon-x1-dev \
    libxcb1-dev \
    libxcb-glx0-dev \
    libxcb-keysyms1-dev \
    libxcb-image0-dev \
    libxcb-shm0-dev \
    libxcb-icccm4-dev \
    libxcb-sync-dev \
    libxcb-xfixes0-dev \
    libxcb-shape0-dev \
    libxcb-randr0-dev \
    libxcb-render-util0-dev \
    libxcb-xinerama0-dev \
 && apt-get clean && rm -rf /var/lib/apt/lists/*

WORKDIR /opt

# Fetch Qt 6.9.1 sources
RUN wget --no-check-certificate \
      https://download.qt.io/official_releases/qt/6.9/6.9.1/single/qt-everywhere-src-6.9.1.tar.xz \
 && tar xf qt-everywhere-src-6.9.1.tar.xz \
 && mv qt-everywhere-src-6.9.1 qt-src

WORKDIR /opt/qt-src

# ---------- Host build (native Qt for Linux, minimal but with needed modules) ----------
RUN mkdir build-host && cd build-host && \
    cmake .. -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/opt/qt-host \
        -DQT_BUILD_EXAMPLES=OFF \
        -DQT_BUILD_TESTS=OFF \
        -DFEATURE_developer_build=OFF \
        -DBUILD_qtlanguageserver=OFF \
        -DBUILD_qt3d=ON \
        -DBUILD_qtmqtt=ON \
        -DBUILD_qtopcua=OFF \
        -DBUILD_qtgrpc=ON \
        -DBUILD_qthttpserver=ON \
        -DBUILD_qtlottie=OFF \
        -DBUILD_qtnetworkauth=ON \
        -DBUILD_qtsvg=ON \
    && cmake --build . --parallel 4 \
    && cmake --install .

# ---------- WASM build (Qt for WebAssembly) ----------
RUN mkdir build-wasm && cd build-wasm && \
    emcmake cmake .. -G Ninja \
        -DCMAKE_BUILD_TYPE=Release \
        -DCMAKE_INSTALL_PREFIX=/opt/qt-wasm \
        -DQT_BUILD_EXAMPLES=OFF \
        -DQT_BUILD_TESTS=OFF \
        -DQT_HOST_PATH=/opt/qt-host \
        -DFEATURE_developer_build=OFF \
        -DQT_FEATURE_thread=ON && \
    ninja qtbase qtdeclarative qtshadertools qtcharts && \
    ninja install

# --- Post-install cleanups inside /opt/qt-wasm ---
# 1) Relax Emscripten version check: error(...) -> warning(...)
#    so qmake doesn't abort if it dislikes the emsdk version string.
RUN set -e; \
    find /opt/qt-wasm -type f -name "*.prf" -print0 | xargs -0 grep -l "This Qt was built with Emscripten version" 2>/dev/null \
    | while read f; do \
        echo "Patching Emscripten version check in $f"; \
        sed -i 's/error(/warning(/g' "$f"; \
      done

# 2) Avoid double FreeType symbols: remove Qt6BundledFreetype from QtGui's qmake metadata
#    This prevents FT_* symbol type mismatches between libQt6Gui.so and libQt6BundledFreetype.a.
RUN set -e; \
    if [ -f /opt/qt-wasm/lib/libQt6Gui.prl ]; then \
      echo "Patching libQt6Gui.prl to drop Qt6BundledFreetype"; \
      sed -i 's/ -lQt6BundledFreetype//g' /opt/qt-wasm/lib/libQt6Gui.prl; \
      sed -i 's# libQt6BundledFreetype\.a##g' /opt/qt-wasm/lib/libQt6Gui.prl; \
    fi


# =========================
# Stage 2: Reusable Qt 6.9.1 WASM Dev Image
# =========================
FROM emscripten/emsdk:3.1.70

ENV DEBIAN_FRONTEND=noninteractive
ENV LC_ALL=C.UTF-8
ENV LANG=C.UTF-8

# Bring in Qt host + WASM from stage 1
COPY --from=qt6-builder /opt/qt-host /opt/qt-host
COPY --from=qt6-builder /opt/qt-wasm /opt/qt-wasm

# Environment for later builds
ENV QT_HOST_PATH=/opt/qt-host
ENV QT_WASM_PATH=/opt/qt-wasm
ENV PATH=$QT_WASM_PATH/bin:$QT_HOST_PATH/bin:$PATH

# qmake/cmake should default to WASM mkspec + platform
ENV QMAKESPEC=wasm-emscripten
ENV QT_QPA_PLATFORM=wasm

# Make sure Emscripten's sysroot can "see" the Qt WASM libs for dependency resolution.
RUN mkdir -p /emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten/pic && \
    for f in /opt/qt-wasm/lib/libQt6*.so; do \
        echo "Linking $(basename "$f") into Emscripten PIC libdir"; \
        ln -sf "$f" /emsdk/upstream/emscripten/cache/sysroot/lib/wasm32-emscripten/pic/$(basename "$f"); \
    done

WORKDIR /work

# Example tag:
#   wiesche89/qt6-wasm:6.9.1-emsdk3.1.70
