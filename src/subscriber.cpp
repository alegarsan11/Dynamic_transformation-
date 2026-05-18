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
