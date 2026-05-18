#!/usr/bin/env bash
set -e

BASE_DIR="$(pwd)"
GENERATOR_DIR="${BASE_DIR}/fastdds_local/generator"
BUILD_SRC_DIR="${BASE_DIR}/dependencias_fuentes/Fast-DDS-Gen"

echo "=========================================================="
echo "📦 1. INSTALANDO ENTORNO JDK EN ARCH LINUX"
echo "=========================================================="
sudo pacman -S --needed git openjdk-src jdk-openjdk curl cmake nlohmann-json openssl --noconfirm

echo ""
echo "=========================================================="
echo "📥 2. COMPILANDO FASTDDS-GEN DESDE SU CÓDIGO FUENTE"
echo "=========================================================="
rm -rf "$BUILD_SRC_DIR"
mkdir -p "${BASE_DIR}/dependencias_fuentes"

# Clonar versión estable oficial
git clone --recurse-submodules https://github.com/eProsima/Fast-DDS-Gen.git "$BUILD_SRC_DIR"
cd "$BUILD_SRC_DIR"
git checkout v3.3.0

# Compilar usando el Gradle Wrapper local del repositorio
chmod +x gradlew
./gradlew assemble

# Guardar el .jar nativo recién construido en nuestro directorio local
mkdir -p "$GENERATOR_DIR"
cp share/fastdds/fastddsgen.jar "$GENERATOR_DIR/fastddsgen.jar"
echo "✅ ¡fastddsgen.jar creado con éxito de forma local!"
ls -lh "$GENERATOR_DIR/fastddsgen.jar"

echo ""
echo "=========================================================="
echo "🧹 3. LIMPIANDO ENTORNOS ANTERIORES Y CREANDO PROYECTO"
echo "=========================================================="
cd "$BASE_DIR"
rm -rf idl src build
mkdir -p idl src

echo ""
echo "=========================================================="
echo "📝 4. CREANDO EL ARCHIVO IDL (Person.idl)"
echo "=========================================================="
cat << 'IDLEF' > idl/Person.idl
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
echo "✅ Archivo idl/Person.idl guardado."

echo ""
echo "=========================================================="
echo "⚙️  5. EJECUTANDO TU FASTDDSGEN RECIÉN COMPILADO"
echo "=========================================================="
cd idl
# Ejecutamos el archivo binario compilado por ti mismo
java -jar "$GENERATOR_DIR/fastddsgen.jar" Person.idl
cd "$BASE_DIR"
echo "✅ Clases C++ y Serializadores DDS generados."

echo ""
echo "=========================================================="
echo "🩹 6. ACOPLANDO SOPORTE JSON AL C++ AUTOGENERADO"
echo "=========================================================="
# Removemos el endif final para inyectar los serializadores adaptados a la API C++11 de eProsima
sed -i '/#endif \/\/ _FAST_DDS_GENERATED_PERSON_H_/d' idl/Person.h

cat << 'JSONPATCH' >> idl/Person.h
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
echo "✅ Inyección de nlohmann/json completada."

echo ""
echo "=========================================================="
echo "📝 7. GENERANDO CMAKE Y NODOS DE APLICACIÓN"
echo "=========================================================="

# --- CMakeLists.txt ---
cat << 'CMAKEEF' > CMakeLists.txt
cmake_minimum_required(VERSION 3.16)
project(FastDDS_Total_IDL_Project CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(CMAKE_PREFIX_PATH "${CMAKE_CURRENT_SOURCE_DIR}/fastdds_local/install")

find_package(fastcdr REQUIRED)
find_package(fastrtps REQUIRED)
find_package(nlohmann_json REQUIRED)

include_directories(${CMAKE_CURRENT_SOURCE_DIR}/idl)

set(IDL_SOURCES 
    ${CMAKE_CURRENT_SOURCE_DIR}/idl/Person.cpp
    ${CMAKE_CURRENT_SOURCE_DIR}/idl/PersonPubSubTypes.cpp
)

add_executable(publisher_node src/publisher.cpp ${IDL_SOURCES})
target_link_libraries(publisher_node PUBLIC fastrtps fastcdr nlohmann_json::nlohmann_json)

add_executable(subscriber_node src/subscriber.cpp ${IDL_SOURCES})
target_link_libraries(subscriber_node PUBLIC fastrtps fastcdr nlohmann_json::nlohmann_json)
CMAKEEF

# --- src/publisher.cpp ---
cat << 'PUBEF' > src/publisher.cpp
#include <iostream>
#include <thread>
#include <chrono>
#include <fastdds/dds/domain/DomainParticipantFactory.hpp>
#include <fastdds/dds/domain/DomainParticipant.hpp>
#include <fastdds/dds/topic/TypeSupport.hpp>
#include <fastdds/dds/publisher/Publisher.hpp>
#include <fastdds/dds/publisher/DataWriter.hpp>
#include "PersonPubSubTypes.h"

using namespace eprosima::fastdds::dds;

int main() {
    DomainParticipant* participant = DomainParticipantFactory::get_instance()->create_participant(0, PARTICIPANT_QOS_DEFAULT);
    if (!participant) return 1;

    TypeSupport type(new PersonPubSubType());
    type.register_type(participant);

    Topic* topic = participant->create_topic("PersonTotalTopic", type.get_type_name(), TOPIC_QOS_DEFAULT);
    Publisher* publisher = participant->create_publisher(PUBLISHER_QOS_DEFAULT);
    DataWriter* writer = publisher->create_datawriter(topic, DATAWRITER_QOS_DEFAULT);

    Person person;
    int counter = 0;
    std::cout << "🚀 Publicador IDL Total se ha iniciado..." << std::endl;

    while (counter < 10) {
        person.name("Alejandro");
        person.age(26);
        person.hobbies({"ArchLinux", "Compilacion_Nativa", "Gradle_Fuentes"});
        
        Pet thor; thor.type("Perro"); thor.pet_name("Thor");
        Pet loki; loki.type("Gato"); loki.pet_name("Loki");
        person.pets({thor, loki});

        writer->write(&person);
        std::cout << ">>> [DDS] Enviado paquete binario estructurado." << std::endl;

        std::this_thread::sleep_for(std::chrono::seconds(2));
        counter++;
    }

    participant->delete_contained_entities();
    DomainParticipantFactory::get_instance()->delete_participant(participant);
    return 0;
}
PUBEF

# --- src/subscriber.cpp ---
cat << 'SUBEF' > src/subscriber.cpp
#include <iostream>
#include <fastdds/dds/domain/DomainParticipantFactory.hpp>
#include <fastdds/dds/domain/DomainParticipant.hpp>
#include <fastdds/dds/topic/TypeSupport.hpp>
#include <fastdds/dds/subscriber/Subscriber.hpp>
#include <fastdds/dds/subscriber/DataReader.hpp>
#include <fastdds/dds/subscriber/DataReaderListener.hpp>
#include <fastdds/dds/subscriber/SampleInfo.hpp>
#include <nlohmann/json.hpp>
#include "PersonPubSubTypes.h"

using namespace eprosima::fastdds::dds;

class SubListener : public DataReaderListener {
public:
    void on_data_available(DataReader* reader) override {
        Person person;
        SampleInfo info;
        if (reader->take_next_sample(&person, &info) == ReturnCode_t::RETCODE_OK) {
            if (info.valid_data) {
                nlohmann::json json_data = person;
                std::cout << "\n✨ [JSON desde IDL Nativo y Autónomo]:" << std::endl;
                std::cout << json_data.dump(4) << std::endl;
                std::cout << "----------------------------------------------------" << std::endl;
            }
        }
    }
};

int main() {
    DomainParticipant* participant = DomainParticipantFactory::get_instance()->create_participant(0, PARTICIPANT_QOS_DEFAULT);
    if (!participant) return 1;

    TypeSupport type(new PersonPubSubType());
    type.register_type(participant);

    Topic* topic = participant->create_topic("PersonTotalTopic", type.get_type_name(), TOPIC_QOS_DEFAULT);
    SubListener listener;
    Subscriber* subscriber = participant->create_subscriber(SUBSCRIBER_QOS_DEFAULT);
    subscriber->create_datareader(topic, DATAREADER_QOS_DEFAULT, &listener);

    std::cout << "📡 Suscriptor escuchando... Pulsa ENTER para salir." << std::endl;
    std::cin.get();

    participant->delete_contained_entities();
    DomainParticipantFactory::get_instance()->delete_participant(participant);
    return 0;
}
SUBEF

echo ""
echo "=========================================================="
echo "🎉 ¡FLUJO COMPLETO FINALIZADO CON ÉXITO!"
echo "=========================================================="
echo "Ya puedes compilar el proyecto ejecutando: ./compilar_app.sh"
