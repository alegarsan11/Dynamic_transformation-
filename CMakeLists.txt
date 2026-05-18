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
