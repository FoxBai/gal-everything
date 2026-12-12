import Foundation
import XCTest
@testable import GalEverythingMac

final class MaterialTrial: XCTestCase {
    func testStudyCorpus() async throws {
        let env=ProcessInfo.processInfo.environment
        var settings=AppSettings()
        settings.llmApiBase=try XCTUnwrap(env["GAL_STUDY_API"])
        settings.llmModel=try XCTUnwrap(env["GAL_STUDY_MODEL"])
        settings.llmApiKey="cloud-key-must-not-be-forwarded"
        let api=try XCTUnwrap(settings.writerAPI(localKey:""))
        let folder=URL(fileURLWithPath:try XCTUnwrap(ProcessInfo.processInfo.environment["GAL_CORPUS"]))
        let files=try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)
        for url in files.sorted(by:{$0.path<$1.path}) where ["pdf","txt"].contains(url.pathExtension) {
            do {
                let name=url.deletingPathExtension().lastPathComponent
                let start=Date()
                let material=try autoreleasepool {
                    try NativeDocumentExtractor.extract(from:url,previewURL:folder.appendingPathComponent(name+".copy"))
                }
                let title=ProjectTitle.suggest(pages:material.pages,filename:material.title,style:.daily)
                let request=GenerateRequestModel(title:title,source_name:url.lastPathComponent,player_name:"悠真",heroine:"chinatsu",style:.daily,max_chapters:10,pages:material.pages)
                let before=Date()
                let game=try XCTUnwrap(GalCoreBridge.generateGameJSON(request:request))
                let stop=Date()
                let jobs=GalCoreBridge.buildRewriteJobs(gameJSON:game)
                let job=try XCTUnwrap(jobs.first(where:{$0.chapter_index>0}) ?? jobs.first)
                let timer=Date()
                let raw=await api.reply(system:job.system_prompt,user:job.user_prompt)
                let reply=try XCTUnwrap(raw)
                let updated=GalCoreBridge.applyRewrite(gameJSON:game,chapterIndex:job.chapter_index,llmOutput:reply)
                let elapsed=Int(Date().timeIntervalSince(timer)*1000)
                if url.pathExtension=="pdf" {
                    // Hold source text and chapter settings constant while removing font hints, then line metadata.
                    for variant in ["unscaled","plain"] {
                        let pages=material.pages.map { page in
                            PageInputModel(page_number:page.page_number,text:page.text,
                                lines:variant=="plain" ? [] : page.lines.map { PageLineInput(text:$0.text,font_scale:nil) })
                        }
                        let input=GenerateRequestModel(title:title,source_name:url.lastPathComponent,player_name:"悠真",
                            heroine:"chinatsu",style:.daily,max_chapters:10,pages:pages)
                        let alternate=try XCTUnwrap(GalCoreBridge.generateGameJSON(request:input))
                        try Data(alternate.utf8).write(to:folder.appendingPathComponent(name+"."+variant))
                    }
                }
                try Data(updated.utf8).write(to:folder.appendingPathComponent(name+".updated"))
                let runtime=try XCTUnwrap(GalRuntimeSession(gameJSON:updated))
                var frame=try XCTUnwrap(runtime.currentFrame())
                var count=0
                while !frame.finished && count<100000 {
                    switch frame.prompt {
                    case .choice, .quiz: frame=try XCTUnwrap(runtime.choose(0))
                    default: frame=try XCTUnwrap(runtime.step())
                    }
                    count+=1
                }
                let restored=try XCTUnwrap(runtime.restore(snapshotJSON:try XCTUnwrap(runtime.snapshotJSON())))
                XCTAssertEqual(restored.progress_ratio,frame.progress_ratio)
                let report:[String:Any]=["api_ms":elapsed,"api_mode":env["GAL_STUDY_MODE"] ?? "unknown","requested_lines":job.lines.count,"sample_chapter":job.chapter_index,
                    "text_pages":material.pages.filter{!$0.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}.count,
                    "chars":material.pages.map{$0.text.unicodeScalars.count}.reduce(0,+),"steps":count,
                    "finished":frame.finished,"extract_ms":Int(before.timeIntervalSince(start)*1000),
                    "generate_ms":Int(stop.timeIntervalSince(before)*1000)]
                try JSONSerialization.data(withJSONObject:report).write(to:folder.appendingPathComponent(name+".stats"))
                try Data(game.utf8).write(to:folder.appendingPathComponent(name+".game"))
                print("TRIAL",name,report)
            } catch { XCTFail("\(url.lastPathComponent) · \(error.localizedDescription)") }
        }
    }
}
