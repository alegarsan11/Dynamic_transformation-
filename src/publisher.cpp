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
    std::cout << "Publicador Estándar Iniciado (Local)..." << std::endl;

    while (counter < 10) {
        person.name = "Alejandro";
        person.age = 26;
        person.hobbies = {"ArchLinux", "DDS_Local", "JSON_Intrusive"};
        person.pets = { {"Perro", "Thor"}, {"Gato", "Loki"} };

        writer->write(&person);
        std::cout << ">>> [DDS Binario] Datos enviados con éxito." << std::endl;

        std::this_thread::sleep_for(std::chrono::seconds(2));
        counter++;
    }

    participant->delete_contained_entities();
    DomainParticipantFactory::get_instance()->delete_participant(participant);
    return 0;
}
