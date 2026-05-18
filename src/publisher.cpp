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
