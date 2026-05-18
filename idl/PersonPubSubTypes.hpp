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
