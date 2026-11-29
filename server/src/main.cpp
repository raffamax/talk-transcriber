#include <iostream>
#include "AudioReceiver.h"
#include "AudioPacket.h"
#include <string>
#include "WhisperEngine.h"
#include <iomanip>
#include <cstring>
#include <unordered_map>
#include <unordered_set>
#include <mutex>
#include <algorithm>
#include <chrono>
#include <atomic>
#include <cmath>
#include "VoiceDetector.h"
#include "WebSocketPublisher.h"

namespace {
using Clock = std::chrono::steady_clock;

struct ActiveChannel {
    ActiveChannel(VoiceDetector::Config config, std::string name, Clock::time_point now, std::uint64_t sequence)
        : detector(config), name(std::move(name)), lastSeen(now), latestSequence(sequence) {}

    VoiceDetector detector;
    std::string name;
    Clock::time_point lastSeen;
    std::uint64_t latestSequence;
};

std::string channelIdentifier(const talk_transcriber::protocol::AudioPacketHeader& header, const std::string& name) {
    if (header.version == talk_transcriber::protocol::kLegacyVersion) return name;

    constexpr char digits[] = "0123456789abcdef";
    std::string id;
    id.reserve(2 * sizeof(header.instanceId));
    for (const auto byte : header.instanceId) {
        id += digits[byte >> 4];
        id += digits[byte & 0x0f];
    }
    return id;
}

std::vector<float> resampleTo16k(const std::vector<float>& input, int sourceRate) {
    if (sourceRate <= 0 || input.empty()) return {};
    if (sourceRate == 16000) return input;
    const auto outputSize = static_cast<std::size_t>(
        std::max(1.0, std::round(input.size() * 16000.0 / sourceRate)));
    std::vector<float> output(outputSize);
    const double scale = static_cast<double>(sourceRate) / 16000.0;
    for (std::size_t i = 0; i < output.size(); ++i) {
        const double position = i * scale;
        const auto left = std::min(static_cast<std::size_t>(position), input.size() - 1);
        const auto right = std::min(left + 1, input.size() - 1);
        const float fraction = static_cast<float>(position - left);
        output[i] = input[left] + (input[right] - input[left]) * fraction;
    }
    return output;
}
}

int main(int argc, char** argv) {
    std::string modelPath;
    bool useGpu = true;
    bool verbose = false;
    std::uint16_t udpPort = talk_transcriber::protocol::kDefaultPort;
    int websocketPort = 39742;
    for (int i = 1; i < argc; ++i) {
        const std::string arg = argv[i];
        if (arg == "--model" && i + 1 < argc) modelPath = argv[++i];
        else if (arg == "--udp-port" && i + 1 < argc) udpPort = static_cast<std::uint16_t>(std::stoi(argv[++i]));
        else if (arg == "--ws-port" && i + 1 < argc) websocketPort = std::stoi(argv[++i]);
        else if (arg == "--cpu") useGpu = false;
        else if (arg == "--verbose") verbose = true;
    }
    WhisperEngine whisper(modelPath, useGpu);
    WebSocketPublisher publisher;
    const bool websocketReady = publisher.start(websocketPort);
    std::mutex vadMutex;
    VoiceDetector::Config defaultVad;
    std::unordered_map<std::string, VoiceDetector::Config> vadConfigs;
    std::unordered_set<std::string> vadResets;
    publisher.setVadControlHandler([&vadMutex, &defaultVad, &vadConfigs, &vadResets](const std::string& channel, float thresholdDb, int releaseMs) {
        std::lock_guard lock(vadMutex);
        auto& config = channel.empty() ? defaultVad : vadConfigs[channel];
        config.threshold = std::pow(10.0f, thresholdDb / 20.0f);
        config.silenceSamples = static_cast<std::size_t>(releaseMs * 48.0);
        if (!channel.empty()) vadResets.insert(channel);
    });
    if (!modelPath.empty()) {
        if (!whisper.ready()) { std::cerr << "Unable to load Whisper model: " << modelPath << "\n"; return 1; }
        std::cout << "Whisper model loaded (Portuguese): " << modelPath << "\n";
    }
    std::unordered_map<std::string, ActiveChannel> activeChannels;
    const auto publishChannelStatus = [&] {
        std::vector<WebSocketPublisher::ChannelStatus> channels;
        channels.reserve(activeChannels.size());
        for (const auto& [id, channel] : activeChannels) channels.push_back({id, channel.name});
        publisher.publishStatus(whisper.ready(), channels);
    };
    const auto expireChannels = [&](Clock::time_point now) {
        return std::erase_if(activeChannels, [now](const auto& entry) {
            return now - entry.second.lastSeen > std::chrono::seconds(30);
        }) > 0;
    };
    std::uint64_t packetsLogged = 0;
    AudioReceiver receiver(udpPort, [&](const auto& header, std::vector<float> samples) {
        const std::string name(header.channelName, strnlen(header.channelName, sizeof(header.channelName)));
        const auto id = channelIdentifier(header, name);
        const auto sequence = header.sequence;
        if (verbose && (packetsLogged++ == 0 || packetsLogged % 50 == 0))
            std::cout << "audio packet channel=" << name << " sequence=" << sequence
                      << " samples=" << samples.size() << " rate=" << header.sampleRate << "\n";
        const auto now = Clock::now();
        VoiceDetector::Config config;
        bool reset;
        {
            std::lock_guard lock(vadMutex);
            reset = vadResets.erase(id) > 0;
            config = defaultVad;
            if (const auto found = vadConfigs.find(id); found != vadConfigs.end()) config = found->second;
        }
        config.silenceSamples = config.silenceSamples > 0 ? config.silenceSamples : static_cast<std::size_t>(header.sampleRate * 0.15);
        auto [it, inserted] = activeChannels.try_emplace(id, config, name, now, sequence);
        auto& channel = it->second;
        channel.lastSeen = now;
        const bool renamed = sequence > channel.latestSequence && channel.name != name;
        if (renamed) channel.name = name;
        channel.latestSequence = std::max(channel.latestSequence, sequence);
        if (reset && !inserted) channel.detector = VoiceDetector(config);

        const bool expired = expireChannels(now);
        if (inserted || renamed || expired) publishChannelStatus();
        auto segment = channel.detector.process(samples.data(), samples.size());
        if (segment.empty() || !whisper.ready()) return;

        const int sourceRate = static_cast<int>(header.sampleRate);
        if (sourceRate <= 0) return;
        auto audio = resampleTo16k(segment, sourceRate);
        const auto inferenceStart = Clock::now();
        auto text = whisper.transcribe(audio);
        const auto latencyMs = static_cast<std::uint64_t>(std::chrono::duration_cast<std::chrono::milliseconds>(Clock::now() - inferenceStart).count());
        if (!text.empty()) {
            std::cout << "transcription channel=" << channel.name << " sequence=" << sequence << " latency_ms=" << latencyMs << ": " << text << "\n";
            publisher.publishFinal(id, channel.name, text, sequence, latencyMs);
        }
    }, [&] {
        if (expireChannels(Clock::now())) publishChannelStatus();
    });
    publishChannelStatus();
    if (!receiver.start()) { std::cerr << "Unable to bind localhost UDP audio receiver\n"; return 1; }
    std::cout << "Talk Transcriber server listening on 127.0.0.1:"
              << udpPort << "\nWebSocket: " << (websocketReady ? "127.0.0.1:" + std::to_string(websocketPort) : "disabled")
              << "\nVerbose UDP logging: " << (verbose ? "on" : "off") << "\nPress Ctrl+C to stop.\n";
    std::cin.get();
    receiver.stop();
    publisher.stop();
    return 0;
}

