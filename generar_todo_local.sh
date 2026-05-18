#!/usr/bin/env bash
set -e

# 1. Detectar el directorio actual de ejecución (100% relativo)
BASE_DIR="$(pwd)"
DEPS_SRC_DIR="${BASE_DIR}/dependencias_fuentes"
INSTALL_DIR="${BASE_DIR}/fastdds_local/install"

echo "=========================================================="
echo " 1. INSTALANDO HERRAMIENTAS DE COMPILACIÓN DEL SISTEMA"
echo "=========================================================="
sudo pacman -S --needed base-devel cmake git nlohmann-json openssl --noconfirm

echo ""
echo "=========================================================="
echo " 2. LIMPIANDO Y PREPARANDO DIRECTORIOS LOCALES"
echo "=========================================================="
rm -rf "$DEPS_SRC_DIR" "$INSTALL_DIR" idl src build
mkdir -p "$DEPS_SRC_DIR" "$INSTALL_DIR" idl src

echo ""
echo "=========================================================="
echo " 3. COMPILANDO FOONATHAN_MEMORY (LOCAL)"
echo "=========================================================="
cd "$DEPS_SRC_DIR"
git clone https://github.com/foonathan/memory.git
cd memory
mkdir build && cd build
cmake .. \
    -DCMAKE_INSTALL_PREFIX="$INSTALL_DIR" \
    -DCMAKE_BUILD_TYPE=Release \
    -DFOONATHAN_MEMORY_BUILD_TOOLS=OFF \
    -DFOONATHAN_MEMORY_BUILD_TESTS=OFF \
    -DFOONATHAN_MEMORY_BUILD_EXAMPLES=OFF
cmake --build . --target install -j$(nproc)

echo ""
echo "=========================================================="
echo " 4. COMPILANDO FAST-CDR (LOCAL)"
echo "=========================================================="
cd "$DEPS_SRC_DIR"
git clone --recurse-submodules https://github.com/eProsima/Fast-CDR.git
cd Fast-CDR
git checkout v2.2.1
mkdir build && cd build
cmake .. -DCMAKE_INSTALL_PREFIX="$INSTALL_DIR" -DCMAKE_BUILD_TYPE=Release
cmake --build . --target install -j$(nproc)

echo ""
echo "=========================================================="
echo " 5. COMPILANDO FAST-DDS (LOCAL + TODOS LOS PARCHES GCC)"
echo "=========================================================="
cd "$DEPS_SRC_DIR"
git clone --recurse-submodules https://github.com/eProsima/Fast-DDS.git
cd Fast-DDS
git checkout v2.14.3

echo " Aplicando parches de cabeceras <cstdint> necesarios para GCC moderno..."
# Parches del Filtro SQL
sed -i '1s/^/#include <cstdint>\n/' src/cpp/fastdds/topic/DDSSQLFilter/DDSFilterValue.hpp
sed -i '1s/^/#include <cstdint>\n/' src/cpp/fastdds/topic/DDSSQLFilter/DDSFilterCompoundCondition.hpp
sed -i '1s/^/#include <cstdint>\n/' src/cpp/fastdds/topic/DDSSQLFilter/DDSFilterPredicate.hpp

# Parches del Módulo de Seguridad (¡Los nuevos que hacían falta!)
sed -i '1s/^/#include <cstdint>\n/' include/fastdds/rtps/security/common/SharedSecretHandle.h
sed -i '1s/^/#include <cstdint>\n/' src/cpp/rtps/security/common/SharedSecretHandle.cpp

mkdir build && cd build
# Forzamos C++17 y obligamos a usar el submódulo interno de Asio para evitar conflictos del sistema
cmake .. \
    -DCMAKE_INSTALL_PREFIX="$INSTALL_DIR" \
    -DCMAKE_PREFIX_PATH="$INSTALL_DIR" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_CXX_STANDARD=17 \
    -DCMAKE_CXX_STANDARD_REQUIRED=ON \
    -DCOMPILE_TOOLS=OFF \
    -DSECURITY=ON \
    -DSQL_FILTERS=OFF \
    -DTHIRDPARTY_Asio=FORCE \
    -DEPROSIMA_BUILD_TESTS=OFF

cmake --build . --target install -j$(nproc)

echo ""
echo "=========================================================="
echo " 6. GENERANDO ARCHIVOS DEL PROYECTO DE TRADUCCIÓN JSON"
echo "=========================================================="
cd "$BASE_DIR"

# --- Escribir CMakeLists.txt de la aplicación ---
cat << 'CMAKEEF' > CMakeLists.txt
cmake_minimum_required(VERSION 3.16)
project(FastDDS_JSON_Project CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(CMAKE_PREFIX_PATH "${CMAKE_CURRENT_SOURCE_DIR}/fastdds_local/install")

find_package(fastcdr REQUIRED)
find_package(fastrtps REQUIRED)
find_package(nlohmann_json REQUIRED)

include_directories(${CMAKE_CURRENT_SOURCE_DIR}/idl)

set(IDL_SOURCES ${CMAKE_CURRENT_SOURCE_DIR}/idl/PersonPubSubTypes.cpp)

add_executable(publisher_node src/publisher.cpp ${IDL_SOURCES})
target_link_libraries(publisher_node PUBLIC fastrtps fastcdr nlohmann_json::nlohmann_json)

add_executable(subscriber_node src/subscriber.cpp ${IDL_SOURCES})
target_link_libraries(subscriber_node PUBLIC fastrtps fastcdr nlohmann_json::nlohmann_json)
CMAKEEF

# --- Escribir Estructura de Datos (Person.hpp) ---
cat << 'HDREF' > idl/Person.hpp
#ifndef PERSON_HPP
#define PERSON_HPP

#include <string>
#include <vector>
#include <cstdint>
#include <nlohmann/json.hpp>

struct Pet {
    std::string type;
    std::string pet_name;
    NLOHMANN_DEFINE_TYPE_INTRUSIVE(Pet, type, pet_name)
};

struct Person {
    std::string name;
    int32_t age;
    std::vector<std::string> hobbies;
    std::vector<Pet> pets;
    NLOHMANN_DEFINE_TYPE_INTRUSIVE(Person, name, age, hobbies, pets)
};
#endif
HDREF

# --- Escribir Serializador (PersonPubSubTypes.hpp) ---
cat << 'TYPESEF' > idl/PersonPubSubTypes.hpp
#ifndef PERSONPUBSUBTYPES_HPP
#define PERSONPUBSUBTYPES_HPP

#include <fastrtps/TopicDataType.h>
#include <fastcdr/Cdr.h>
#include "Person.hpp"

class PersonPubSubType : public eprosima::fastrtps::TopicDataType {
public:
    PersonPubSubType() {
        setName("Person");
        m_typeSize = 2048;
        m_isGetKeyDefined = false;
    }

    bool serialize(void* data, eprosima::fastrtps::rtps::SerializedPayload_t* payload) override {
        Person* p = static_cast<Person*>(data);
        eprosima::fastcdr::FastBuffer fastbuffer(reinterpret_cast<char*>(payload->data), payload->max_size);
        eprosima::fastcdr::Cdr serializer(fastbuffer);
        serializer << p->name;
        serializer << p->age;
        serializer << static_cast<uint32_t>(p->hobbies.size());
        for (const auto& hobby : p->hobbies) serializer << hobby;
        serializer << static_cast<uint32_t>(p->pets.size());
        for (const auto& pet : p->pets) {
            serializer << pet.type;
            serializer << pet.pet_name;
        }
        payload->length = static_cast<uint32_t>(serializer.get_serialized_data_length());
        return true;
    }

    bool deserialize(eprosima::fastrtps::rtps::SerializedPayload_t* payload, void* data) override {
        Person* p = static_cast<Person*>(data);
        eprosima::fastcdr::FastBuffer fastbuffer(reinterpret_cast<char*>(payload->data), payload->length);
        eprosima::fastcdr::Cdr deserializer(fastbuffer);
        deserializer >> p->name;
        deserializer >> p->age;
        uint32_t hobbies_size;
        deserializer >> hobbies_size;
        p->hobbies.resize(hobbies_size);
        for (uint32_t i = 0; i < hobbies_size; ++i) deserializer >> p->hobbies[i];
        uint32_t pets_size;
        deserializer >> pets_size;
        p->pets.resize(pets_size);
        for (uint32_t i = 0; i < pets_size; ++i) {
            deserializer >> p->pets[i].type;
            deserializer >> p->pets[i].pet_name;
        }
        return true;
    }

    std::function<uint32_t()> getSerializedSizeProvider(void* data) override {
        return [data]() -> uint32_t { return 2048; };
    }

    bool getKey(void* data, eprosima::fastrtps::rtps::InstanceHandle_t* handle, bool force_md5) override {
        (void)data; (void)handle; (void)force_md5; return false;
    }

    void* createData() override { return reinterpret_cast<void*>(new Person()); }
    void deleteData(void* data) override { delete reinterpret_cast<Person*>(data); }
};
#endif
TYPESEF

echo '#include "PersonPubSubTypes.hpp"' > idl/PersonPubSubTypes.cpp

# --- Escribir Nodo Publicador (src/publisher.cpp) ---
cat << 'PUBEF' > src/publisher.cpp
#include <iostream>
#include <thread>
#include <chrono>
#include <fastdds/dds/domain/DomainParticipantFactory.hpp>
#include <fastdds/dds/domain/DomainParticipant.hpp>
#include <fastdds/dds/topic/TypeSupport.hpp>
#include <fastdds/dds/publisher/Publisher.hpp>
#include <fastdds/dds/publisher/DataWriter.hpp>
#include "PersonPubSubTypes.hpp"

using namespace eprosima::fastdds::dds;

int main() {
    DomainParticipant* participant = DomainParticipantFactory::get_instance()->create_participant(0, PARTICIPANT_QOS_DEFAULT);
    if (!participant) return 1;

    TypeSupport type(new PersonPubSubType());
    type.register_type(participant);

    Topic* topic = participant->create_topic("PersonEstandarTopic", type.get_type_name(), TOPIC_QOS_DEFAULT);
    Publisher* publisher = participant->create_publisher(PUBLISHER_QOS_DEFAULT);
    DataWriter* writer = publisher->create_datawriter(topic, DATAWRITER_QOS_DEFAULT);

    Person person;
    int counter = 0;
    std::cout << " Publicador Estándar Iniciado (Local)..." << std::endl;

    while (counter < 10) {
        person.name = "Alejandro";
        person.age = 26;
        person.hobbies = {"ArchLinux", "DDS_Local", "JSON_Intrusive"};
        person.pets = { {"Perro", "Thor"}, {"Gato", "Loki"} };

        writer->write(&person);
        std::cout << ">>> [DDS Binario] Datos enviados con éxito." << std::endl;

        std::thread::sleep_for(std::chrono::seconds(2));
        counter++;
    }

    participant->delete_contained_entities();
    DomainParticipantFactory::get_instance()->delete_participant(participant);
    return 0;
}
PUBEF

# --- Escribir Nodo Suscriptor (src/subscriber.cpp) ---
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
#include "PersonPubSubTypes.hpp"

using namespace eprosima::fastdds::dds;

class SubListener : public DataReaderListener {
public:
    void on_data_available(DataReader* reader) override {
        Person person;
        SampleInfo info;
        if (reader->take_next_sample(&person, &info) == ReturnCode_t::RETCODE_OK) {
            if (info.valid_data) {
                nlohmann::json json_data = person;
                std::cout << "\n [JSON Traducido desde DDS Nivel Local]:" << std::endl;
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

    Topic* topic = participant->create_topic("PersonEstandarTopic", type.get_type_name(), TOPIC_QOS_DEFAULT);
    SubListener listener;
    Subscriber* subscriber = participant->create_subscriber(SUBSCRIBER_QOS_DEFAULT);
    subscriber->create_datareader(topic, DATAREADER_QOS_DEFAULT, &listener);

    std::cout << " Suscriptor Estándar escuchando... Pulsa ENTER para salir." << std::endl;
    std::cin.get();

    participant->delete_contained_entities();
    DomainParticipantFactory::get_instance()->delete_participant(participant);
    return 0;
}
SUBEF

echo ""
echo "=========================================================="
echo " ¡ENTORNO LOCAL COMPLETO GENERADO CON ÉXITO!"
echo "=========================================================="
echo "Las dependencias binarias están aisladas en: ./fastdds_local"
echo "El código del proyecto está listo para compilar."
