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
