#!/usr/bin/env bash
set -e

BASE_DIR="$(pwd)"
GENERATOR_DIR="${BASE_DIR}/fastdds_local/generator"
IDL_DIR="${BASE_DIR}/idl"

echo "=========================================================="
echo "🔍 1. VERIFICANDO EL JAR GENERADOR"
echo "=========================================================="
if [ ! -f "$GENERATOR_DIR/fastddsgen.jar" ]; then
    echo "❌ ¡Falta el archivo JAR! Compílalo primero con el script de los fuentes."
    exit 1
fi
echo "✅ JAR detectado en: $GENERATOR_DIR/fastddsgen.jar"

echo ""
echo "=========================================================="
echo "📝 2. CREANDO EL ARCHIVO IDL PURO"
echo "=========================================================="
rm -rf "$IDL_DIR"
mkdir -p "$IDL_DIR"

cat << 'IDLEF' > "$IDL_DIR/Person.idl"
struct Pet {
    string type;
    string pet_name;
};

struct Person {
    string name;
    long age;
    sequence<string> hobbies;
    sequence<Pet> pets;
};
IDLEF
echo "✅ Archivo Person.idl listo."

echo ""
echo "=========================================================="
echo "⚙️  3. AUTOGENERANDO CÓDIGO C++ CON JAVA"
echo "=========================================================="
cd "$IDL_DIR"
# ¡Aquí está la magia! El JAR lee el IDL y escupe todo el código C++
java -jar "$GENERATOR_DIR/fastddsgen.jar" -replace Person.idl
cd "$BASE_DIR"

echo "✅ Código autogenerado correctamente. Archivos creados:"
ls -l "$IDL_DIR"/*.cxx "$IDL_DIR"/*.h

echo ""
echo "=========================================================="
echo "🩹 4. INYECTANDO SOPORTE JSON (NLOHMANN)"
echo "=========================================================="
# El código autogenerado no sabe de JSON, así que le inyectamos las funciones
# justo antes del #endif final.
sed -i '/#endif \/\/ _FAST_DDS_GENERATED_PERSON_H_/d' "$IDL_DIR/Person.h"

cat << 'JSONPATCH' >> "$IDL_DIR/Person.h"

#include <nlohmann/json.hpp>

inline void to_json(nlohmann::json& j, const Pet& p) {
    j = nlohmann::json{{"type", p.type()}, {"pet_name", p.pet_name()}};
}
inline void from_json(const nlohmann::json& j, Pet& p) {
    p.type(j.at("type").get<std::string>());
    p.pet_name(j.at("pet_name").get<std::string>());
}

inline void to_json(nlohmann::json& j, const Person& p) {
    j = nlohmann::json{
        {"name", p.name()},
        {"age", p.age()},
        {"hobbies", p.hobbies()},
        {"pets", p.pets()}
    };
}
inline void from_json(const nlohmann::json& j, Person& p) {
    p.name(j.at("name").get<std::string>());
    p.age(j.at("age").get<int32_t>());
    p.hobbies(j.at("hobbies").get<std::vector<std::string>>());
    p.pets(j.at("pets").get<std::vector<Pet>>());
}

#endif // _FAST_DDS_GENERATED_PERSON_H_
JSONPATCH
echo "✅ Funciones to_json y from_json acopladas al código de eProsima."

echo ""
echo "=========================================================="
echo "📝 5. ACTUALIZANDO CMAKE PARA RECONOCER LOS .CXX"
echo "=========================================================="
cat << 'CMAKEEF' > CMakeLists.txt
cmake_minimum_required(VERSION 3.16)
project(FastDDS_Autogen_Project CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_PREFIX_PATH "${CMAKE_CURRENT_SOURCE_DIR}/fastdds_local/install")

find_package(fastcdr REQUIRED)
find_package(fastrtps REQUIRED)
find_package(nlohmann_json REQUIRED)

include_directories(${CMAKE_CURRENT_SOURCE_DIR}/idl)

# ATENCIÓN: Ahora usamos los .cxx que autogenera el JAR
set(IDL_SOURCES 
    ${CMAKE_CURRENT_SOURCE_DIR}/idl/Person.cxx
    ${CMAKE_CURRENT_SOURCE_DIR}/idl/PersonPubSubTypes.cxx
    ${CMAKE_CURRENT_SOURCE_DIR}/idl/PersonTypeObjectSupport.cxx
)

add_executable(publisher_node src/publisher.cpp ${IDL_SOURCES})
target_link_libraries(publisher_node PUBLIC fastrtps fastcdr nlohmann_json::nlohmann_json)

add_executable(subscriber_node src/subscriber.cpp ${IDL_SOURCES})
target_link_libraries(subscriber_node PUBLIC fastrtps fastcdr nlohmann_json::nlohmann_json)
CMAKEEF

echo "✅ CMake configurado."
echo "=========================================================="
echo "🎉 ¡LISTO! Ya puedes hacer ./compilar_app.sh"
echo "=========================================================="
