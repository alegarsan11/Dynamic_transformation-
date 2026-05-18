#!/usr/bin/env bash
set -e

BASE_DIR="$(pwd)"
GENERATOR_DIR="${BASE_DIR}/fastdds_local/generator"
IDL_DIR="${BASE_DIR}/idl"
SRC_DIR="${BASE_DIR}/src"

echo "=========================================================="
echo "📝 1. CREANDO EL ARCHIVO IDL GEOESPACIAL (GeoFeature.idl)"
echo "=========================================================="
rm -rf "$IDL_DIR" "$SRC_DIR" build
mkdir -p "$IDL_DIR" "$SRC_DIR"

# SOLUCIÓN: Cambiamos el nombre de la estructura a GeometryData para no chocar
cat << 'IDLEF' > "$IDL_DIR/GeoFeature.idl"
struct Position2D {
    double longitude;
    double latitude;
};

struct GeometryData {
    string type; // "Point", "LineString", o "Polygon"
    sequence<Position2D> coordinates;
};

struct GeoFeature {
    string type; // Siempre "Feature"
    GeometryData geometry; // Ahora sí: Tipo distinto al nombre de la variable
    string properties; // Cadena de texto que contendrá un JSON
};
IDLEF
echo "✅ Archivo GeoFeature.idl creado sin conflictos."

echo ""
echo "=========================================================="
echo "⚙️  2. AUTOGENERANDO CÓDIGO C++ CON TU JAR LOCAL"
echo "=========================================================="
cd "$IDL_DIR"
java -jar "$GENERATOR_DIR/fastddsgen.jar" -replace GeoFeature.idl
cd "$BASE_DIR"

echo ""
echo "=========================================================="
echo "🩹 3. INYECTANDO TRADUCTOR GEOJSON REAL EN EL C++"
echo "=========================================================="
sed -i '/#endif \/\/ _FAST_DDS_GENERATED_GEOFEATURE_H_/d' "$IDL_DIR/GeoFeature.h"

cat << 'JSONPATCH' >> "$IDL_DIR/GeoFeature.h"

#include <nlohmann/json.hpp>

// Conversión para la posición individual [lon, lat]
inline void to_json(nlohmann::json& j, const Position2D& p) {
    j = nlohmann::json{p.longitude(), p.latitude()};
}
inline void from_json(const nlohmann::json& j, Position2D& p) {
    p.longitude(j.at(0).get<double>());
    p.latitude(j.at(1).get<double>());
}

// Conversión para el objeto GeometryData
inline void to_json(nlohmann::json& j, const GeometryData& g) {
    j = nlohmann::json{{"type", g.type()}};
    
    if (g.type() == "Point" && !g.coordinates().empty()) {
        j["coordinates"] = g.coordinates().at(0);
    } else {
        j["coordinates"] = g.coordinates();
    }
}
inline void from_json(const nlohmann::json& j, GeometryData& g) {
    g.type(j.at("type").get<std::string>());
    if (g.type() == "Point") {
        Position2D p;
        from_json(j.at("coordinates"), p);
        g.coordinates({p});
    } else {
        g.coordinates(j.at("coordinates").get<std::vector<Position2D>>());
    }
}

// Conversión para la Feature Completa (Mapea a GeoJSON estándar)
inline void to_json(nlohmann::json& j, const GeoFeature& f) {
    j = nlohmann::json{
        {"type", f.type()},
        {"geometry", f.geometry()},
        {"properties", nlohmann::json::parse(f.properties())}
    };
}
inline void from_json(const nlohmann::json& j, GeoFeature& f) {
    f.type(j.at("type").get<std::string>());
    f.geometry(j.at("geometry").get<GeometryData>());
    f.properties(j.at("properties").dump());
}

#endif // _FAST_DDS_GENERATED_GEOFEATURE_H_
JSONPATCH
echo "✅ Mapeo GeoJSON inyectado con éxito sobre GeometryData."

echo ""
echo "=========================================================="
echo "📝 4. ACTUALIZANDO CMAKE PARA LAS NUEVAS FUENTES"
echo "=========================================================="
cat << 'CMAKEEF' > CMakeLists.txt
cmake_minimum_required(VERSION 3.16)
project(FastDDS_GeoJSON_Project CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_PREFIX_PATH "${CMAKE_CURRENT_SOURCE_DIR}/fastdds_local/install")

find_package(fastcdr REQUIRED)
find_package(fastrtps REQUIRED)
find_package(nlohmann_json REQUIRED)

include_directories(${CMAKE_CURRENT_SOURCE_DIR}/idl)

set(IDL_SOURCES 
    ${CMAKE_CURRENT_SOURCE_DIR}/idl/GeoFeature.cxx
    ${CMAKE_CURRENT_SOURCE_DIR}/idl/GeoFeaturePubSubTypes.cxx
)

add_executable(publisher_node src/publisher.cpp ${IDL_SOURCES})
target_link_libraries(publisher_node PUBLIC fastrtps fastcdr nlohmann_json::nlohmann_json)

add_executable(subscriber_node src/subscriber.cpp ${IDL_SOURCES})
target_link_libraries(subscriber_node PUBLIC fastrtps fastcdr nlohmann_json::nlohmann_json)
CMAKEEF

echo ""
echo "=========================================================="
echo "📝 5. ESCRIBIENDO TRANSMISIÓN DE DATOS GEOGRÁFICOS"
echo "=========================================================="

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
#include "GeoFeaturePubSubTypes.h"

using namespace eprosima::fastdds::dds;

int main() {
    DomainParticipant* participant = DomainParticipantFactory::get_instance()->create_participant(0, PARTICIPANT_QOS_DEFAULT);
    if (!participant) return 1;

    TypeSupport type(new GeoFeaturePubSubType());
    type.register_type(participant);

    Topic* topic = participant->create_topic("GeoJsonOficialTopic", type.get_type_name(), TOPIC_QOS_DEFAULT);
    Publisher* publisher = participant->create_publisher(PUBLISHER_QOS_DEFAULT);
    DataWriter* writer = publisher->create_datawriter(topic, DATAWRITER_QOS_DEFAULT);

    GeoFeature feature;
    feature.type("Feature");
    
    GeometryData geom;
    geom.type("Point");
    Position2D plaza_mayor;
    plaza_mayor.longitude(-3.707398);
    plaza_mayor.latitude(40.415363);
    geom.coordinates({plaza_mayor});
    feature.geometry(geom);

    nlohmann::json props = {
        {"lugar", "Plaza Mayor, Madrid"},
        {"os_utilizado", "Arch Linux"},
        {"estado", "Estable"},
        {"datos_extra", {{"cobertura", "100%"}, {"id_nodo", 42}}}
    };
    feature.properties(props.dump());

    int counter = 0;
    std::cout << "🚀 Publicador GeoJSON Iniciado..." << std::endl;

    while (counter < 10) {
        writer->write(&feature);
        std::cout << ">>> [DDS Geo] Enviadas coordenadas: [" 
                  << plaza_mayor.longitude() << ", " << plaza_mayor.latitude() << "]" << std::endl;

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
#include "GeoFeaturePubSubTypes.h"

using namespace eprosima::fastdds::dds;

class SubListener : public DataReaderListener {
public:
    void on_data_available(DataReader* reader) override {
        GeoFeature feature;
        SampleInfo info;
        if (reader->take_next_sample(&feature, &info) == ReturnCode_t::RETCODE_OK) {
            if (info.valid_data) {
                nlohmann::json geojson = feature;
                std::cout << "\n🗺️  [NUEVA ENTRADA GeoJSON DETECTADA VIA DDS]:" << std::endl;
                std::cout << geojson.dump(4) << std::endl;
                std::cout << "----------------------------------------------------" << std::endl;
            }
        }
    }
};

int main() {
    DomainParticipant* participant = DomainParticipantFactory::get_instance()->create_participant(0, PARTICIPANT_QOS_DEFAULT);
    if (!participant) return 1;

    TypeSupport type(new GeoFeaturePubSubType());
    type.register_type(participant);

    Topic* topic = participant->create_topic("GeoJsonOficialTopic", type.get_type_name(), TOPIC_QOS_DEFAULT);
    SubListener listener;
    Subscriber* subscriber = participant->create_subscriber(SUBSCRIBER_QOS_DEFAULT);
    subscriber->create_datareader(topic, DATAREADER_QOS_DEFAULT, &listener);

    std::cout << "📡 Escuchando telemetría GeoJSON... Pulsa ENTER para salir." << std::endl;
    std::cin.get();

    participant->delete_contained_entities();
    DomainParticipantFactory::get_instance()->delete_participant(participant);
    return 0;
}
SUBEF

echo "✅ Arquitectura GeoJSON lista y corregida."
echo "Puedes compilar con: ./compilar_app.sh"
