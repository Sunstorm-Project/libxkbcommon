PKG_CODE="SSTxkbc"
VERSION="1.13.1"
# Upstream moved hosting; xkbcommon.org/download/ now 404s for 1.13.1.
# Use the GitHub archive tarball (git-tag archive).  Note: tag is
# `xkbcommon-<ver>`, so archive top dir is `libxkbcommon-xkbcommon-<ver>/`
# — we rename it to the expected layout after extract.
URL="https://github.com/xkbcommon/libxkbcommon/archive/refs/tags/xkbcommon-${VERSION}.tar.gz"
SHA256="aeb951964c2f7ecc08174cb5517962d157595e9e3f38fc4a130b91dc2f9fec18"

build_libxkbcommon() {
    banner "Building: libxkbcommon ${VERSION}"
    local staging_destination="${STAGING}/libxkbcommon"
    local source_directory="${WORK}/libxkbcommon-${VERSION}"
    local build_directory="${WORK}/libxkbcommon-build"
    rm -rf "$staging_destination" "${source_directory}" "${build_directory}"

    ensure_deps libxkbcommon

    download "${URL}" "${SOURCES}/libxkbcommon-${VERSION}.tar.gz"
    verify_sha256 "${SOURCES}/libxkbcommon-${VERSION}.tar.gz" "${SHA256}"
    cd "$WORK" && tar xf "${SOURCES}/libxkbcommon-${VERSION}.tar.gz"
    # GitHub archive extracts as `libxkbcommon-xkbcommon-<ver>/`; rename.
    if [ -d "${WORK}/libxkbcommon-xkbcommon-${VERSION}" ] && \
       [ ! -d "${source_directory}" ]; then
        mv "${WORK}/libxkbcommon-xkbcommon-${VERSION}" "${source_directory}"
    fi

    # libxkbcommon is meson-only. Ensure meson + ninja are available.
    if ! command -v meson >/dev/null 2>&1; then
        log "  Installing meson + ninja..."
        pip3 install --break-system-packages --quiet meson ninja 2>/dev/null \
            || pip3 install --quiet meson ninja 2>/dev/null
    fi

    local meson_cross_file="${WORK}/libxkbcommon-cross.ini"
    cat > "${meson_cross_file}" <<MESONEOF
[binaries]
c = '${CC}'
cpp = '${CXX}'
ar = '${AR}'
strip = '${STRIP}'
pkg-config = 'pkg-config'

[host_machine]
system = 'sunos'
cpu_family = 'sparc'
cpu = 'sparc'
endian = 'big'

[properties]
sys_root = '${SYSROOT}'
pkg_config_libdir = '${SYSROOT}${PREFIX}/lib/pkgconfig:${SYSROOT}${PREFIX}/share/pkgconfig'

[built-in options]
c_args = ['-I${SYSROOT}${PREFIX}/include', '--sysroot=${SYSROOT}', '-D__EXTENSIONS__', '-U_FILE_OFFSET_BITS']
c_link_args = ['--sysroot=${SYSROOT}', '-R${PREFIX}/lib', '-lsolcompat', '-ldl', '-lresolv', '-lnsl', '-lsocket']
MESONEOF

    log "  Configuring libxkbcommon with meson..."
    meson setup \
        --cross-file="${meson_cross_file}" \
        --prefix="${PREFIX}" \
        -Denable-docs=false \
        -Denable-wayland=false \
        -Denable-x11=true \
        -Denable-xkbregistry=false \
        -Denable-tools=false \
        -Ddefault_library=static \
        "${build_directory}" \
        "${source_directory}" \
        > "${LOGS}/libxkbcommon-meson.log" 2>&1 \
    || { log "  libxkbcommon meson FAILED:"; tail -30 "${LOGS}/libxkbcommon-meson.log"; return 1; }

    log "  Building libxkbcommon..."
    ninja -C "${build_directory}" -j"${NPROC}" > "${LOGS}/libxkbcommon-ninja.log" 2>&1 \
    || { log "  libxkbcommon build FAILED:"; tail -30 "${LOGS}/libxkbcommon-ninja.log"; return 1; }

    log "  Installing libxkbcommon to staging..."
    DESTDIR="${staging_destination}" ninja -C "${build_directory}" install \
        > "${LOGS}/libxkbcommon-install.log" 2>&1 \
    || { log "  libxkbcommon install FAILED:"; tail -30 "${LOGS}/libxkbcommon-install.log"; return 1; }

    # Stage for downstream (Qt needs libxkbcommon)
    cp -rP "${staging_destination}${PREFIX}/lib"/libxkbcommon* "${SYSROOT}${PREFIX}/lib/" 2>/dev/null || true
    cp -r  "${staging_destination}${PREFIX}/include"/* "${SYSROOT}${PREFIX}/include/" 2>/dev/null || true
    mkdir -p "${SYSROOT}${PREFIX}/lib/pkgconfig"
    cp "${staging_destination}${PREFIX}/lib/pkgconfig"/xkbcommon*.pc \
        "${SYSROOT}${PREFIX}/lib/pkgconfig/" 2>/dev/null || true

    pkg_staging "${PKG_CODE}" "${VERSION}" "${staging_destination}" "${PACKAGES_DIR}/libxkbcommon"
}
