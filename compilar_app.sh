#!/usr/bin/env bash
set -e

# Detectar directorio raíz de forma 100% relativa
BASE_DIR="$(pwd)"
BUILD_DIR="${BASE_DIR}/build"

echo "=========================================================="
echo " 0. APLICANDO RED DE SEGURIDAD AL CÓDIGO FUENTE"
echo "=========================================================="
if [ -f "${BASE_DIR}/src/publisher.cpp" ]; then
    echo "Asegurando que std::this_thread::sleep_for esté bien escrito..."
    sed -i 's/std::thread::sleep_for/std::this_thread::sleep_for/g' "${BASE_DIR}/src/publisher.cpp"
fi

echo ""
echo "=========================================================="
echo "  1. PREPARANDO ENTORNO DE COMPILACIÓN"
echo "=========================================================="
if [ -d "$BUILD_DIR" ]; then
    echo " Limpiando compilaciones residuales antiguas..."
    rm -rf "$BUILD_DIR"
fi
mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"

echo ""
echo "=========================================================="
echo "  2. CONFIGURANDO PROYECTO CON CMAKE"
echo "=========================================================="
cmake ..

echo ""
echo "=========================================================="
echo " 3. COMPILANDO EJECUTABLES (PUBLISHER Y SUBSCRIBER)"
echo "=========================================================="
cmake --build . -- -j$(nproc)

echo ""
echo "=========================================================="
echo " ¡TODO COMPILADO CORRECTAMENTE DESDE RUTAS RELATIVAS!"
echo "=========================================================="
echo "Los binarios están listos en la carpeta: ./build"
echo ""
echo "Ejecución rápida (abre dos pestañas de la terminal aquí mismo):"
echo "   Pestaña 1: ./build/subscriber_node"
echo "   Pestaña 2: ./build/publisher_node"
echo "=========================================================="
