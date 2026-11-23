#pragma once
#ifdef VISION_VULKAN_X11
#define VK_USE_PLATFORM_XLIB_KHR
#endif
#ifdef VISION_VULKAN_WAYLAND
#define VK_USE_PLATFORM_WAYLAND_KHR
#endif
#include <vulkan/vulkan.h>
#include <algorithm>
#include <atomic>
#include <cstring>
#include <cstdlib>
#include <memory>
#include <mutex>
#include <vector>
#include "VulkanShader.hpp"


namespace vision_vulkan {
/// Owns the shared Vulkan device, compute pipeline, and serialized command submission state.
struct Device {
    VkInstance instance = VK_NULL_HANDLE;
    VkDevice logical = VK_NULL_HANDLE;
    VkPhysicalDevice physical = VK_NULL_HANDLE;
    uint32_t family = 0;
    bool presentation = false, x11 = false, wayland = false;
    VkQueue queue = VK_NULL_HANDLE;
    VkDescriptorSetLayout layout = VK_NULL_HANDLE;
    VkPipelineLayout pipelineLayout = VK_NULL_HANDLE;
    VkPipeline pipeline = VK_NULL_HANDLE;
    VkCommandPool commands = VK_NULL_HANDLE;
    VkDescriptorPool descriptors = VK_NULL_HANDLE;
    VkPhysicalDeviceMemoryProperties memory{};
    VkPhysicalDeviceProperties properties{};
    std::mutex mutex;
    std::atomic<int> readbacks{0};

    Device() {
        VkApplicationInfo app{VK_STRUCTURE_TYPE_APPLICATION_INFO};
        app.apiVersion = VK_API_VERSION_1_0;
        VkInstanceCreateInfo info{VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO};
        info.pApplicationInfo = &app;
        uint32_t extensionCount = 0;
        vkEnumerateInstanceExtensionProperties(nullptr, &extensionCount, nullptr);
        std::vector<VkExtensionProperties> advertised(extensionCount);
        vkEnumerateInstanceExtensionProperties(nullptr, &extensionCount, advertised.data());
        const auto supports = [&](const char* name) {
            return std::any_of(advertised.begin(), advertised.end(), [name](const VkExtensionProperties& property) {
                return std::strcmp(property.extensionName, name) == 0;
            });
        };
        std::vector<const char*> extensions;
        if (supports(VK_KHR_SURFACE_EXTENSION_NAME)) {
            #ifdef VISION_VULKAN_X11
            x11 = supports(VK_KHR_XLIB_SURFACE_EXTENSION_NAME);
            if (x11) extensions.push_back(VK_KHR_XLIB_SURFACE_EXTENSION_NAME);
            #endif
            #ifdef VISION_VULKAN_WAYLAND
            wayland = supports(VK_KHR_WAYLAND_SURFACE_EXTENSION_NAME);
            if (wayland) extensions.push_back(VK_KHR_WAYLAND_SURFACE_EXTENSION_NAME);
            #endif
            presentation = !extensions.empty();
            if (presentation) extensions.push_back(VK_KHR_SURFACE_EXTENSION_NAME);
        }
        info.enabledExtensionCount = extensions.size();
        info.ppEnabledExtensionNames = extensions.data();

        if (vkCreateInstance(&info, nullptr, &instance) != VK_SUCCESS) return;
        uint32_t count = 0;
        if (vkEnumeratePhysicalDevices(instance, &count, nullptr) != VK_SUCCESS || !count) return;
        std::vector<VkPhysicalDevice> devices(count);
        if (vkEnumeratePhysicalDevices(instance, &count, devices.data()) != VK_SUCCESS) return;
        for (auto candidate : devices) {
            VkPhysicalDeviceProperties candidateProperties;
            vkGetPhysicalDeviceProperties(candidate, &candidateProperties);
            if (physical && candidateProperties.deviceType == VK_PHYSICAL_DEVICE_TYPE_CPU) continue;
            uint32_t families = 0;
            vkGetPhysicalDeviceQueueFamilyProperties(candidate, &families, nullptr);
            std::vector<VkQueueFamilyProperties> queues(families);
            vkGetPhysicalDeviceQueueFamilyProperties(candidate, &families, queues.data());
            for (uint32_t i = 0; i < families; ++i)
                if (queues[i].queueCount && (queues[i].queueFlags & VK_QUEUE_COMPUTE_BIT)) {
                    physical = candidate;
                    family = i;
                    properties = candidateProperties;
                    break;
                }
            if (physical && properties.deviceType != VK_PHYSICAL_DEVICE_TYPE_CPU) break;
        }
        if (!physical) return;
        vkGetPhysicalDeviceMemoryProperties(physical, &memory);
        const float priority = 1;
        VkDeviceQueueCreateInfo queueInfo{VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO};
        queueInfo.queueFamilyIndex = family;
        queueInfo.queueCount = 1;
        queueInfo.pQueuePriorities = &priority;
        VkDeviceCreateInfo deviceInfo{VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO};
        deviceInfo.queueCreateInfoCount = 1;
        deviceInfo.pQueueCreateInfos = &queueInfo;
        const char* swapchain = VK_KHR_SWAPCHAIN_EXTENSION_NAME;
        if (presentation) {
            uint32_t count = 0;
            vkEnumerateDeviceExtensionProperties(physical, nullptr, &count, nullptr);
            std::vector<VkExtensionProperties> extensions(count);
            vkEnumerateDeviceExtensionProperties(physical, nullptr, &count, extensions.data());
            presentation = std::any_of(extensions.begin(), extensions.end(), [swapchain](const VkExtensionProperties& property) {
                return std::strcmp(property.extensionName, swapchain) == 0;
            });
            if (presentation) {
                deviceInfo.enabledExtensionCount = 1;
                deviceInfo.ppEnabledExtensionNames = &swapchain;
            }
        }
        if (vkCreateDevice(physical, &deviceInfo, nullptr, &logical) != VK_SUCCESS) return;
        vkGetDeviceQueue(logical, family, 0, &queue);
        VkDescriptorSetLayoutBinding bindings[4]{};
        for (uint32_t i = 0; i < 4; ++i)
            bindings[i] = {i, VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 1, VK_SHADER_STAGE_COMPUTE_BIT, nullptr};
        VkDescriptorSetLayoutCreateInfo layoutInfo{VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO};
        layoutInfo.bindingCount = 4;
        layoutInfo.pBindings = bindings;
        if (vkCreateDescriptorSetLayout(logical, &layoutInfo, nullptr, &layout) != VK_SUCCESS) return;
        VkPipelineLayoutCreateInfo pipelineInfo{VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO};
        pipelineInfo.setLayoutCount = 1;
        pipelineInfo.pSetLayouts = &layout;
        if (vkCreatePipelineLayout(logical, &pipelineInfo, nullptr, &pipelineLayout) != VK_SUCCESS) return;
        VkShaderModuleCreateInfo shaderInfo{VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO};
        shaderInfo.codeSize = sizeof(visionVulkanShader);
        shaderInfo.pCode = visionVulkanShader;
        VkShaderModule shader;
        if (vkCreateShaderModule(logical, &shaderInfo, nullptr, &shader) != VK_SUCCESS) return;
        VkComputePipelineCreateInfo compute{VK_STRUCTURE_TYPE_COMPUTE_PIPELINE_CREATE_INFO};
        compute.stage = {VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO};
        compute.stage.stage = VK_SHADER_STAGE_COMPUTE_BIT;
        compute.stage.module = shader;
        compute.stage.pName = "main";
        compute.layout = pipelineLayout;
        auto status = vkCreateComputePipelines(logical, VK_NULL_HANDLE, 1, &compute, nullptr, &pipeline);
        vkDestroyShaderModule(logical, shader, nullptr);
        if (status != VK_SUCCESS) return;
        VkCommandPoolCreateInfo commandInfo{VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO};
        commandInfo.queueFamilyIndex = family;
        if (vkCreateCommandPool(logical, &commandInfo, nullptr, &commands) != VK_SUCCESS) return;
        VkDescriptorPoolSize poolSize{VK_DESCRIPTOR_TYPE_STORAGE_BUFFER, 4};
        VkDescriptorPoolCreateInfo poolInfo{VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO};
        poolInfo.maxSets = 1;
        poolInfo.poolSizeCount = 1;
        poolInfo.pPoolSizes = &poolSize;
        vkCreateDescriptorPool(logical, &poolInfo, nullptr, &descriptors);
    }

    ~Device() {
        if (logical) {
            vkDestroyDescriptorPool(logical, descriptors, nullptr);
            vkDestroyCommandPool(logical, commands, nullptr);
            vkDestroyPipeline(logical, pipeline, nullptr);
            vkDestroyPipelineLayout(logical, pipelineLayout, nullptr);
            vkDestroyDescriptorSetLayout(logical, layout, nullptr);
            vkDestroyDevice(logical, nullptr);
        }
        if (instance) vkDestroyInstance(instance, nullptr);
    }
};

// Retain the device through process shutdown because Haxe owns buffer lifetimes.
/// Accesses the shared native device and its command submission state.
inline Device& device() { static auto instance = new Device(); return *instance; }
/// Reports whether the device completed initialization.
inline bool available() { return device().descriptors != VK_NULL_HANDLE; }
inline const char* adapterName() { return device().properties.deviceName; }
/// Returns the count of image readbacks recorded by the device.
inline int readbackCount() { return device().readbacks.load(); }
inline bool hardware() { return available() && device().properties.deviceType != VK_PHYSICAL_DEVICE_TYPE_CPU; }

/// Owns the native pixel allocation and records its raster dimensions.
struct Buffer {
    VkBuffer handle = VK_NULL_HANDLE;
    VkDeviceMemory allocation = VK_NULL_HANDLE;
    VkDeviceSize size;
    int width = 0, height = 0;
    void* mapped = nullptr;

    explicit Buffer(VkDeviceSize size) : size(size) {}
    ~Buffer() {
        auto logical = device().logical;
        if (mapped) vkUnmapMemory(logical, allocation);
        vkDestroyBuffer(logical, handle, nullptr);
        vkFreeMemory(logical, allocation, nullptr);
    }

    bool initialize(const void* input) {
        auto& gpu = device();
        VkBufferCreateInfo info{VK_STRUCTURE_TYPE_BUFFER_CREATE_INFO};
        info.size = size;
        info.usage = VK_BUFFER_USAGE_STORAGE_BUFFER_BIT | VK_BUFFER_USAGE_TRANSFER_SRC_BIT | VK_BUFFER_USAGE_TRANSFER_DST_BIT;
        if (vkCreateBuffer(gpu.logical, &info, nullptr, &handle) != VK_SUCCESS) return false;
        VkMemoryRequirements requirements;
        vkGetBufferMemoryRequirements(gpu.logical, handle, &requirements);
        constexpr auto flags = VK_MEMORY_PROPERTY_HOST_VISIBLE_BIT | VK_MEMORY_PROPERTY_HOST_COHERENT_BIT;
        uint32_t index = 0;
        while (index < gpu.memory.memoryTypeCount &&
               (!(requirements.memoryTypeBits & (1u << index)) ||
                (gpu.memory.memoryTypes[index].propertyFlags & flags) != flags)) ++index;
        if (index == gpu.memory.memoryTypeCount) return false;
        VkMemoryAllocateInfo memoryInfo{VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO};
        memoryInfo.allocationSize = requirements.size;
        memoryInfo.memoryTypeIndex = index;
        if (vkAllocateMemory(gpu.logical, &memoryInfo, nullptr, &allocation) != VK_SUCCESS ||
            vkBindBufferMemory(gpu.logical, handle, allocation, 0) != VK_SUCCESS ||
            vkMapMemory(gpu.logical, allocation, 0, size, 0, &mapped) != VK_SUCCESS) return false;
        if (input) std::memcpy(mapped, input, size);
        return true;
    }
};

/// Allocates storage for the requested raster dimensions.
inline Buffer* allocate(int width, int height, const unsigned char* bytes = nullptr) {
    if (!available() || width <= 0 || height <= 0) return nullptr;
    auto& limits = device().properties.limits;
    const VkDeviceSize size = VkDeviceSize(width) * height * 4;
    if (size > limits.maxStorageBufferRange || (width + 15u) / 16 > limits.maxComputeWorkGroupCount[0]
        || (height + 15u) / 16 > limits.maxComputeWorkGroupCount[1]) return nullptr;
    std::unique_ptr<Buffer> result(new Buffer(size));
    result->width = width;
    result->height = height;
    return result->initialize(bytes) ? result.release() : nullptr;
}
/// Creates a native raster and initializes it from packed ARGB bytes.
inline Buffer* upload(int width, int height, const unsigned char* bytes) { return allocate(width, height, bytes); }
/// Frees the native raster and its associated allocation.
inline void release(Buffer* buffer) { delete buffer; }
/// Copies the current native raster into a CPU byte buffer.
inline bool download(Buffer* buffer, unsigned char* bytes) {
    if (!buffer) return false;
    std::memcpy(bytes, buffer->mapped, buffer->size);
    ++device().readbacks;
    return true;
}

/// Records one compute pass, including the buffer barriers, descriptor bindings and dispatch.
/// Selected passes copy the input first when the result needs separate storage.
/// The submission completes before the function returns.
inline bool dispatch(Buffer* source, Buffer* result, int width, int height, int mode, int value, double stepX, double stepY,
        int kernelWidth, int kernelHeight, int x, int y, int w, int h, const unsigned char* weights, const unsigned char* regionBytes = nullptr, Buffer* mask = nullptr) {
    const int* region = reinterpret_cast<const int*>(regionBytes);
    if (!source || !result || kernelWidth * kernelHeight > 81) return false;
    auto& gpu = device();
    std::lock_guard<std::mutex> lock(gpu.mutex);
    struct Parameters {
        int sourceWidth, sourceHeight, width, height, mode;
        uint32_t value;
        int kernelWidth, kernelHeight, x, y, w, h;
        float stepX, stepY, weights[81];
        int regionX, regionY, regionWidth, regionHeight, hasMask;
    } data = {source->width, source->height, width, height, mode, uint32_t(value),
              kernelWidth, kernelHeight, x, y, w, h, float(stepX), float(stepY)};
    data.regionX = region ? region[0] : 0;
    data.regionY = region ? region[1] : 0;
    data.regionWidth = region ? region[2] : width;
    data.regionHeight = region ? region[3] : height;
    data.hasMask = mask != nullptr;
    static_assert(sizeof(Parameters) == 100 * 4, "Shader parameters must use 32-bit words");
    for (int i = 0; i < kernelWidth * kernelHeight; ++i) {
        double weight;
        std::memcpy(&weight, weights + i * sizeof(double), sizeof(double));
        data.weights[i] = float(weight);
    }
    Buffer parameters(sizeof(data));
    if (!parameters.initialize(&data)) return false;
    if (vkResetDescriptorPool(gpu.logical, gpu.descriptors, 0) != VK_SUCCESS ||
        vkResetCommandPool(gpu.logical, gpu.commands, 0) != VK_SUCCESS) return false;
    VkDescriptorSetAllocateInfo descriptorInfo{VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO};
    descriptorInfo.descriptorPool = gpu.descriptors;
    descriptorInfo.descriptorSetCount = 1;
    descriptorInfo.pSetLayouts = &gpu.layout;
    VkDescriptorSet descriptor;
    if (vkAllocateDescriptorSets(gpu.logical, &descriptorInfo, &descriptor) != VK_SUCCESS) return false;
    VkDescriptorBufferInfo buffers[] = {{source->handle, 0, source->size},
        {result->handle, 0, result->size}, {parameters.handle, 0, parameters.size},
        {mask ? mask->handle : source->handle, 0, mask ? mask->size : source->size}};
    VkWriteDescriptorSet writes[4]{};
    for (uint32_t i = 0; i < 4; ++i) {
        writes[i].sType = VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET;
        writes[i].dstSet = descriptor;
        writes[i].dstBinding = i;
        writes[i].descriptorCount = 1;
        writes[i].descriptorType = VK_DESCRIPTOR_TYPE_STORAGE_BUFFER;
        writes[i].pBufferInfo = &buffers[i];
    }
    vkUpdateDescriptorSets(gpu.logical, 4, writes, 0, nullptr);
    VkCommandBufferAllocateInfo commandInfo{VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO};
    commandInfo.commandPool = gpu.commands;
    commandInfo.level = VK_COMMAND_BUFFER_LEVEL_PRIMARY;
    commandInfo.commandBufferCount = 1;
    VkCommandBuffer command;
    if (vkAllocateCommandBuffers(gpu.logical, &commandInfo, &command) != VK_SUCCESS) return false;
    VkCommandBufferBeginInfo begin{VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO};
    begin.flags = VK_COMMAND_BUFFER_USAGE_ONE_TIME_SUBMIT_BIT;
    if (vkBeginCommandBuffer(command, &begin) != VK_SUCCESS) return false;
    if (region && source != result) {
        VkMemoryBarrier beforeCopy{VK_STRUCTURE_TYPE_MEMORY_BARRIER};
        beforeCopy.srcAccessMask = VK_ACCESS_SHADER_WRITE_BIT;
        beforeCopy.dstAccessMask = VK_ACCESS_TRANSFER_READ_BIT;
        vkCmdPipelineBarrier(command, VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT,
            0, 1, &beforeCopy, 0, nullptr, 0, nullptr);
        VkBufferCopy copy{0, 0, source->size};
        vkCmdCopyBuffer(command, source->handle, result->handle, 1, &copy);
    }
    VkMemoryBarrier inputBarrier{VK_STRUCTURE_TYPE_MEMORY_BARRIER};
    inputBarrier.srcAccessMask = VK_ACCESS_SHADER_WRITE_BIT | VK_ACCESS_TRANSFER_WRITE_BIT;
    inputBarrier.dstAccessMask = VK_ACCESS_SHADER_READ_BIT | VK_ACCESS_SHADER_WRITE_BIT;
    vkCmdPipelineBarrier(command, VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT | VK_PIPELINE_STAGE_TRANSFER_BIT,
        VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT, 0, 1, &inputBarrier, 0, nullptr, 0, nullptr);
    vkCmdBindPipeline(command, VK_PIPELINE_BIND_POINT_COMPUTE, gpu.pipeline);
    vkCmdBindDescriptorSets(command, VK_PIPELINE_BIND_POINT_COMPUTE, gpu.pipelineLayout, 0, 1, &descriptor, 0, nullptr);
    if (data.regionWidth > 0 && data.regionHeight > 0)
        vkCmdDispatch(command, (data.regionWidth + 15) / 16, (data.regionHeight + 15) / 16, 1);
    VkMemoryBarrier outputBarrier{VK_STRUCTURE_TYPE_MEMORY_BARRIER};
    outputBarrier.srcAccessMask = VK_ACCESS_SHADER_WRITE_BIT;
    outputBarrier.dstAccessMask = VK_ACCESS_HOST_READ_BIT;
    vkCmdPipelineBarrier(command, VK_PIPELINE_STAGE_COMPUTE_SHADER_BIT,
        VK_PIPELINE_STAGE_HOST_BIT, 0, 1, &outputBarrier, 0, nullptr, 0, nullptr);
    auto status = vkEndCommandBuffer(command);
    if (status == VK_SUCCESS) {
        VkSubmitInfo submit{VK_STRUCTURE_TYPE_SUBMIT_INFO};
        submit.commandBufferCount = 1;
        submit.pCommandBuffers = &command;
        status = vkQueueSubmit(gpu.queue, 1, &submit, VK_NULL_HANDLE);
        if (status == VK_SUCCESS) status = vkQueueWaitIdle(gpu.queue);
    }
    vkFreeCommandBuffers(gpu.logical, gpu.commands, 1, &command);
    return status == VK_SUCCESS;
}
/// Runs the selected filter, reusing a writable resource for eligible selected point operations.
inline Buffer* filter(Buffer* source, int width, int height, int mode, int value, double stepX, double stepY,
        int kernelWidth, int kernelHeight, int x, int y, int w, int h, const unsigned char* weights,
        const unsigned char* regionBytes = nullptr, Buffer* mask = nullptr) {
    const int* region = reinterpret_cast<const int*>(regionBytes);
    const bool inPlace = region && mode >= 4 && mode <= 8;
    if (inPlace) return dispatch(source, source, width, height, mode, value, stepX, stepY,
        kernelWidth, kernelHeight, x, y, w, h, weights, regionBytes, mask) ? source : nullptr;
    std::unique_ptr<Buffer> result(allocate(width, height));
    return dispatch(source, result.get(), width, height, mode, value, stepX, stepY,
        kernelWidth, kernelHeight, x, y, w, h, weights, regionBytes, mask) ? result.release() : nullptr;
}
/// Alpha-blends a source raster into the target at the specified pixel offset.
inline bool composite(Buffer* target, Buffer* source, int x, int y, bool invert) {
    return dispatch(source, target, target->width, target->height, 10, invert ? 1 : 0,
        0, 0, 0, 0, x, y, 0, 0, nullptr);
}

}
