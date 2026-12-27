import Foundation
import DomChatContracts

/// SillyTavern V1 / V2 / V3 PNG & JSON Character Card reader & writer.
/// Handles `ccv3` and `chara` PNG `tEXt` / `iTXt` / `zTXt` chunks plus embedded `character_book` & `regex_scripts`.
public final class PNGCharacterCardCodec: CharacterCardCodecProtocol, Sendable {
    private static let pngSignature: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
    private let lorebookEngine = LorebookEngine()
    private let regexCodec = SillyTavernRegexCodec()

    public init() {}

    public func parseCharacterCard(data: Data, fileName: String? = nil) throws -> ParsedCharacterCard {
        let isPNG = data.count >= 8 && Array(data.prefix(8)) == Self.pngSignature
        let jsonString: String
        let avatarBytes: Data?

        if isPNG {
            let chunks = extractPNGTextChunks(from: data)
            let preferredKeys = ["ccv3", "chara", "character", "card", "ccv2", "card_data", "tavern", "sillytavern"]
            var rawPayload: String?
            for key in preferredKeys {
                if let match = chunks.first(where: { $0.key.lowercased() == key }) {
                    rawPayload = match.value
                    break
                }
            }
            if rawPayload == nil {
                rawPayload = chunks.values.first { candidate in
                    let decoded = decodeBase64UTF8(candidate) ?? candidate
                    return decoded.contains("\"name\"") || decoded.contains("\"data\"")
                }
            }
            guard let payload = rawPayload else {
                throw CodecError.invalidJSON("No character card metadata found inside PNG.")
            }
            jsonString = decodeBase64UTF8(payload) ?? payload
            avatarBytes = data
        } else {
            var raw = (String(data: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if raw.hasPrefix("\u{FEFF}") { raw.removeFirst() }
            if raw.hasPrefix("ey"), !raw.hasPrefix("{"), let decoded = decodeBase64UTF8(raw) {
                raw = decoded
            }
            jsonString = raw
            avatarBytes = nil
        }

        return try parseCharacterJSON(jsonString, avatarBytes: avatarBytes, fileName: fileName)
    }

    public func exportCharacterCardV2JSON(_ assistant: AssistantProfile) throws -> String {
        let card: [String: Any] = [
            "spec": "chara_card_v2",
            "spec_version": "2.0",
            "data": [
                "name": assistant.name,
                "description": (assistant.creatorNotes?.isEmpty == false ? assistant.creatorNotes : nil) ?? "",
                "personality": assistant.personality ?? "",
                "scenario": assistant.scenario ?? "",
                "first_mes": assistant.firstMessage,
                "mes_example": assistant.exampleDialogue ?? "",
                "system_prompt": assistant.systemPrompt,
                "post_history_instructions": "",
                "alternate_greetings": assistant.alternateGreetings,
                "tags": assistant.tags,
                "character_version": assistant.characterVersion ?? "1.0",
                "creator": assistant.creator ?? "",
                "creator_notes": assistant.creatorNotes ?? "",
            ] as [String: Any],
        ]
        let data = try JSONSerialization.data(withJSONObject: card, options: [.prettyPrinted, .sortedKeys])
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    public func exportCharacterCardPNG(_ assistant: AssistantProfile, basePNGData: Data) throws -> Data {
        guard basePNGData.count >= 8 && Array(basePNGData.prefix(8)) == Self.pngSignature else {
            throw CodecError.invalidJSON("Base image must be a valid PNG file.")
        }
        let jsonStr = try exportCharacterCardV2JSON(assistant)
        let b64 = Data(jsonStr.utf8).base64EncodedString()
        return try embedPNGTextChunk(pngData: basePNGData, keyword: "chara", text: b64)
    }

    // MARK: - JSON Unwrapper (V1 / V2 / V3 / Chub wrappers)

    private func parseCharacterJSON(_ jsonStr: String, avatarBytes: Data?, fileName: String?) throws -> ParsedCharacterCard {
        guard let rawData = jsonStr.data(using: .utf8),
              let parsedAny = try? JSONSerialization.jsonObject(with: rawData) else {
            throw CodecError.invalidJSON("Invalid JSON inside character card.")
        }

        var rootDict: [String: Any]
        if let arr = parsedAny as? [[String: Any]], let first = arr.first {
            rootDict = first
        } else if let dict = parsedAny as? [String: Any] {
            rootDict = dict
        } else {
            throw CodecError.invalidJSON("Unsupported character card JSON root.")
        }

        if let b64 = rootDict["chara"] as? String, b64.hasPrefix("ey"),
           let decoded = decodeBase64UTF8(b64),
           let innerData = decoded.data(using: .utf8),
           let innerObj = try? JSONSerialization.jsonObject(with: innerData) as? [String: Any] {
            rootDict = innerObj
        }

        let wrappers = ["character", "definition", "card", "bot", "chara", "character_data", "char"]
        for _ in 0..<4 {
            var stepped = false
            for key in wrappers {
                if let child = rootDict[key] as? [String: Any],
                   child["name"] != nil || child["data"] != nil || child["char_name"] != nil {
                    rootDict = child
                    stepped = true
                    break
                }
            }
            if !stepped { break }
        }

        let dataObj = (rootDict["data"] as? [String: Any]) ?? rootDict
        let name = firstString(dataObj, rootDict, keys: ["name", "char_name", "character_name", "title"]) ?? "Imported Character"
        let description = firstString(dataObj, rootDict, keys: ["description", "char_persona", "persona"]) ?? ""
        let personality = firstString(dataObj, rootDict, keys: ["personality", "char_personality"]) ?? ""
        let scenario = firstString(dataObj, rootDict, keys: ["scenario", "world_scenario"]) ?? ""
        let sys = firstString(dataObj, rootDict, keys: ["system_prompt", "main_prompt", "prompt"]) ?? ""
        let examples = firstString(dataObj, rootDict, keys: ["mes_example", "example_dialogs", "example_dialogue"]) ?? ""
        let firstMes = firstString(dataObj, rootDict, keys: ["first_mes", "first_message", "char_greeting", "greeting"]) ?? ""
        let creator = firstString(dataObj, rootDict, keys: ["creator", "author"])
        let creatorNotes = firstString(dataObj, rootDict, keys: ["creator_notes", "creator_comment"])
        let characterVersion = firstString(dataObj, rootDict, keys: ["character_version", "version"])
        let postHistory = firstString(dataObj, rootDict, keys: ["post_history_instructions"]) ?? ""
        let tags: [String] = (dataObj["tags"] as? [String]) ?? (rootDict["tags"] as? [String]) ?? []
        let altGreetings: [String] = {
            if let strs = (dataObj["alternate_greetings"] as? [String]) ?? (rootDict["alternate_greetings"] as? [String]) {
                return strs
            }
            if let objs = (dataObj["alternate_greetings"] as? [[String: Any]]) ?? (rootDict["alternate_greetings"] as? [[String: Any]]) {
                return objs.compactMap { ($0["content"] as? String) ?? ($0["text"] as? String) ?? ($0["message"] as? String) }
            }
            return []
        }()

        let combinedSystemPrompt: String = {
            var base: String
            if !sys.isEmpty && !personality.isEmpty && !sys.contains(personality) {
                base = "\(sys)\n\n\(personality)"
            } else if !sys.isEmpty {
                base = sys
            } else if !personality.isEmpty && !description.isEmpty && !personality.contains(description) {
                base = "\(description)\n\n\(personality)"
            } else {
                base = !personality.isEmpty ? personality : description
            }
            if !postHistory.isEmpty && !base.contains(postHistory) {
                base += "\n\n\(postHistory)"
            }
            return base
        }()

        var embeddedLorebook: Lorebook? = nil
        if let bookDict = (dataObj["character_book"] as? [String: Any]) ?? (rootDict["character_book"] as? [String: Any]) {
            let lb = lorebookEngine.parseTavernBookDict(bookDict, fallbackName: "\(name) Lorebook")
            if !lb.entries.isEmpty { embeddedLorebook = lb }
        }

        let embeddedRegexes = (try? regexCodec.parseSingleJSON(jsonStr, fileName: fileName)) ?? []

        let profile = AssistantProfile(
            id: UUID(),
            name: name,
            displayName: name,
            chatName: name,
            avatar: .dummy,
            systemPrompt: combinedSystemPrompt,
            firstMessage: firstMes,
            alternateGreetings: altGreetings.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty },
            scenario: scenario.isEmpty ? nil : scenario,
            personality: personality.isEmpty ? nil : personality,
            exampleDialogue: examples.isEmpty ? nil : examples,
            creatorNotes: creatorNotes ?? (description.isEmpty ? nil : description),
            creator: creator,
            characterVersion: characterVersion,
            tags: tags.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty },
            enabledLorebookIds: embeddedLorebook.map { Set([$0.id]) } ?? []
        )

        return ParsedCharacterCard(
            assistant: profile,
            embeddedLorebook: embeddedLorebook,
            embeddedRegexes: embeddedRegexes,
            avatarImageData: avatarBytes
        )
    }

    // MARK: - Low-Level PNG Chunk Parser & Injector

    private func extractPNGTextChunks(from data: Data) -> [String: String] {
        var result: [String: String] = [:]
        var offset = 8
        while offset + 8 <= data.count {
            let len = Int(readUInt32BigEndian(data, at: offset))
            let typeData = data.subdata(in: (offset + 4)..<(offset + 8))
            let chunkType = String(data: typeData, encoding: .ascii) ?? ""
            let bodyStart = offset + 8
            let bodyEnd = bodyStart + len
            guard bodyEnd + 4 <= data.count else { break }

            if chunkType == "tEXt" {
                let body = data.subdata(in: bodyStart..<bodyEnd)
                if let nullIdx = body.firstIndex(of: 0) {
                    let key = String(data: body[..<nullIdx], encoding: .isoLatin1) ?? ""
                    let val = String(data: body[body.index(after: nullIdx)...], encoding: .utf8)
                        ?? String(data: body[body.index(after: nullIdx)...], encoding: .isoLatin1)
                        ?? ""
                    if !key.isEmpty { result[key] = val }
                }
            } else if chunkType == "iTXt" {
                let body = data.subdata(in: bodyStart..<bodyEnd)
                if let nullIdx = body.firstIndex(of: 0), body.index(after: nullIdx) < body.endIndex {
                    let key = String(data: body[..<nullIdx], encoding: .utf8) ?? ""
                    let afterKey = body[body.index(after: nullIdx)...]
                    // Format: compressionFlag(1), compressionMethod(1), lang\0, transKey\0, text
                    if afterKey.count >= 2 {
                        let compFlag = afterKey[afterKey.startIndex]
                        var cursor = afterKey.index(afterKey.startIndex, offsetBy: 2)
                        if let nul1 = afterKey[cursor...].firstIndex(of: 0) {
                            cursor = afterKey.index(after: nul1)
                            if cursor < afterKey.endIndex, let nul2 = afterKey[cursor...].firstIndex(of: 0) {
                                let textSlice = afterKey[afterKey.index(after: nul2)...]
                                if compFlag == 1, let decompressed = try? (Data(textSlice) as NSData).decompressed(using: .zlib) as Data {
                                    result[key] = String(data: decompressed, encoding: .utf8) ?? ""
                                } else {
                                    result[key] = String(data: textSlice, encoding: .utf8) ?? ""
                                }
                            }
                        }
                    }
                }
            } else if chunkType == "zTXt" {
                let body = data.subdata(in: bodyStart..<bodyEnd)
                if let nullIdx = body.firstIndex(of: 0), body.index(after: nullIdx) < body.endIndex {
                    let key = String(data: body[..<nullIdx], encoding: .isoLatin1) ?? ""
                    let compStart = body.index(afterKeyStart: nullIdx, in: body)
                    if let compStart, compStart < body.endIndex {
                        let compressed = Data(body[compStart...])
                        if let decompressed = try? (compressed as NSData).decompressed(using: .zlib) as Data {
                            result[key] = String(data: decompressed, encoding: .utf8) ?? ""
                        }
                    }
                }
            } else if chunkType == "IEND" {
                break
            }

            offset = bodyEnd + 4
        }
        return result
    }

    private func embedPNGTextChunk(pngData: Data, keyword: String, text: String) throws -> Data {
        var out = Data(Self.pngSignature)
        var offset = 8
        let newChunk = buildPNGChunk(
            type: "tEXt",
            body: Data((keyword + "\0" + text).utf8)
        )
        var inserted = false

        while offset + 8 <= pngData.count {
            let len = Int(readUInt32BigEndian(pngData, at: offset))
            let typeData = pngData.subdata(in: (offset + 4)..<(offset + 8))
            let chunkType = String(data: typeData, encoding: .ascii) ?? ""
            let totalChunkLen = 12 + len
            guard offset + totalChunkLen <= pngData.count else { break }

            // Replace/strip existing chara & ccv3 metadata chunks so stale V3 chunks never revert edits
            if chunkType == "tEXt" || chunkType == "iTXt" || chunkType == "zTXt" {
                let body = pngData.subdata(in: (offset + 8)..<(offset + 8 + len))
                if let nullIdx = body.firstIndex(of: 0) {
                    let existingKey = (String(data: body[..<nullIdx], encoding: .isoLatin1) ?? "").lowercased()
                    if existingKey == keyword.lowercased() || existingKey == "ccv3" || existingKey == "chara" {
                        offset += totalChunkLen
                        continue
                    }
                }
            }
            if chunkType == "IEND" && !inserted {
                out.append(newChunk)
                inserted = true
            }
            out.append(pngData.subdata(in: offset..<(offset + totalChunkLen)))
            offset += totalChunkLen
        }
        if !inserted { out.append(newChunk) }
        return out
    }

    private func buildPNGChunk(type: String, body: Data) -> Data {
        var chunk = Data()
        var lenBE = UInt32(body.count).bigEndian
        chunk.append(Data(bytes: &lenBE, count: 4))
        let typeData = Data(type.utf8.prefix(4))
        chunk.append(typeData)
        chunk.append(body)
        var crcInput = Data(typeData)
        crcInput.append(body)
        var crcBE = crc32(crcInput).bigEndian
        chunk.append(Data(bytes: &crcBE, count: 4))
        return chunk
    }

    private func crc32(_ data: Data) -> UInt32 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in data {
            crc ^= UInt32(byte)
            for _ in 0..<8 {
                let mask = UInt32(bitPattern: -Int32(crc & 1))
                crc = (crc >> 1) ^ (0xEDB8_8320 & mask)
            }
        }
        return ~crc
    }

    private func readUInt32BigEndian(_ data: Data, at offset: Int) -> UInt32 {
        UInt32(data[offset]) << 24 |
        UInt32(data[offset + 1]) << 16 |
        UInt32(data[offset + 2]) << 8 |
        UInt32(data[offset + 3])
    }

    private func decodeBase64UTF8(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = Data(base64Encoded: trimmed, options: .ignoreUnknownCharacters) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }

    private func firstString(_ a: [String: Any], _ b: [String: Any], keys: [String]) -> String? {
        for k in keys {
            if let v = (a[k] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty { return v }
            if let v = (b[k] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty { return v }
        }
        return nil
    }
}

private extension Data {
    func index(afterKeyStart nullIdx: Index, in data: Data) -> Index? {
        let next = data.index(after: nullIdx)
        guard next < data.endIndex else { return nil }
        return data.index(after: next)
    }
}
