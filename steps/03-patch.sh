#!/bin/bash -eux

PATCHES="$PWD/patches"
SOURCE="${PDFium_SOURCE_DIR:-pdfium}"
OS="${PDFium_TARGET_OS:?}"
TARGET_CPU="${PDFium_TARGET_CPU:?}"
TARGET_ENVIRONMENT="${PDFium_TARGET_ENVIRONMENT:-}"
ENABLE_V8=${PDFium_ENABLE_V8:-false}
BUILD_TYPE=${PDFium_BUILD_TYPE:-shared}

apply_patch() {
  local FILE="$1"
  local DIR="${2:-.}"
  patch --verbose -p1 -d "$DIR" -i "$FILE"
}

pushd "${SOURCE}"

case "$BUILD_TYPE" in
  shared)
    [ "$OS" != "emscripten" ] && apply_patch "$PATCHES/shared_library.patch"
    ;;
  static)
    apply_patch "$PATCHES/static_library.patch"
    ;;
esac

apply_patch "$PATCHES/public_headers.patch"
# PdfReader: content stream writer fixes (Type3 fonts, colors, shadings,
# Tc/Tw, subset fonts sharing a name, inline images)
apply_patch "$PATCHES/pdfeditor/content_generator.patch"
# PdfReader: FPDF_Begin/EndContentGeneration (shared resources found once per
# batch instead of once per page)
apply_patch "$PATCHES/pdfeditor/batch_generation.patch"
# PdfReader: CPDFSDK_Widget::SetTopVisibleIndex stores /TI (list box shows the
# selected item)
apply_patch "$PATCHES/pdfeditor/listbox_top_index.patch"
# PdfReader: layers (optional content groups): list, show / hide, copy a
# layer's marks onto new objects
apply_patch "$PATCHES/pdfeditor/layers.patch"
# PdfReader: incremental updates of xref stream files write /Type /XRef
apply_patch "$PATCHES/pdfeditor/xref_stream_type.patch"
# PdfReader: character codes and positions of text objects (exact redaction)
apply_patch "$PATCHES/pdfeditor/text_chars.patch"
# PdfReader: consecutive text objects with the same graphics state share one
# BT ... ET block when content is regenerated (rewritten pages stay small)
apply_patch "$PATCHES/pdfeditor/compact_text.patch"
# PdfReader: FPDFAnnot_SetLinkedAnnot (replies: /IRT to another annotation)
apply_patch "$PATCHES/pdfeditor/annot_link.patch"
# PdfReader: parser recursion depth counter per thread (a shared counter raced
# by two threads could block parsing of every document until restart)
apply_patch "$PATCHES/pdfeditor/parser_depth_thread_local.patch"
apply_patch "$PATCHES/clang_rt.patch" build

[ "$ENABLE_V8" == "true" ] && apply_patch "$PATCHES/v8/pdfium.patch"

case "$OS" in
  android)
    apply_patch "$PATCHES/android/build.patch" build
    ;;

  ios)
    apply_patch "$PATCHES/ios/pdfium.patch"
    [ "$ENABLE_V8" == "true" ] && apply_patch "$PATCHES/ios/v8.patch" v8
    ;;

  mac)
    apply_patch "$PATCHES/mac/build.patch" build
    ;;

  linux)
    [ "$ENABLE_V8" == "true" ] && apply_patch "$PATCHES/linux/v8.patch" v8
    ;;

  emscripten)
    apply_patch "$PATCHES/wasm/pdfium.patch"
    apply_patch "$PATCHES/wasm/build.patch" build
    if [ "$ENABLE_V8" == "true" ]; then
      apply_patch "$PATCHES/wasm/v8.patch" v8
    fi
    mkdir -p "build/config/wasm"
    cp "$PATCHES/wasm/config.gn" "build/config/wasm/BUILD.gn"
    ;;

  win)
    apply_patch "$PATCHES/win/build.patch" build

    VERSION=${PDFium_VERSION:-0.0.0.0}
    YEAR=$(date +%Y)
    VERSION_CSV=${VERSION//./,}
    export YEAR VERSION VERSION_CSV
    envsubst < "$PATCHES/win/resources.rc" > "resources.rc"
    ;;
esac

case "$TARGET_ENVIRONMENT" in
  musl)
    apply_patch "$PATCHES/musl/pdfium.patch"
    apply_patch "$PATCHES/musl/build.patch" build
    mkdir -p "build/toolchain/linux/musl"
    cp "$PATCHES/musl/toolchain.gn" "build/toolchain/linux/musl/BUILD.gn"
    ;;
esac

case "$TARGET_CPU" in
  mipsel|mips64el)
    apply_patch "$PATCHES/mips64el/build.patch" build
    apply_patch "$PATCHES/mips64el/highway.patch" third_party/highway/src
    ;;
  ppc64)
    apply_patch "$PATCHES/ppc64/pdfium.patch"
    apply_patch "$PATCHES/ppc64/build.patch" build
    ;;
esac

popd
