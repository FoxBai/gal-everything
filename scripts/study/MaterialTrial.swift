import Foundation
import XCTest
@testable import GalEverythingMac

final class MaterialTrial: XCTestCase {
    func testStudyCorpus() throws {
        let folder=URL(fileURLWithPath:try XCTUnwrap(ProcessInfo.processInfo.environment["GAL_CORPUS"]))
        let files=try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)
        for url in files.sorted(by:{$0.path<$1.path}) where ["pdf","txt"].contains(url.pathExtension) {
            do { try autoreleasepool {
                let name=url.deletingPathExtension().lastPathComponent
                let start=Date()
                let material=try NativeDocumentExtractor.extract(from:url,previewURL:folder.appendingPathComponent(name+".copy"))
                let title=ProjectTitle.suggest(pages:material.pages,filename:material.title,style:.daily)
                let request=GenerateRequestModel(title:title,source_name:url.lastPathComponent,player_name:"悠真",heroine:"chinatsu",style:.daily,max_chapters:10,pages:material.pages)
                let before=Date()
                let game=try XCTUnwrap(GalCoreBridge.generateGameJSON(request:request))
                let stop=Date()
                let jobs=GalCoreBridge.buildRewriteJobs(gameJSON:game)
                let first=try XCTUnwrap(jobs.first(where:{$0.chapter_index>0}) ?? jobs.first)
                let job=DialogueRewriteJob(chapter_index:first.chapter_index,chapter_title:first.chapter_title,
                    system_prompt:first.system_prompt,user_prompt:first.user_prompt,lines:Array(first.lines.prefix(2)))
                let path=try String(contentsOf:folder.appendingPathComponent("runner.path"),encoding:.utf8)
                let timer=Date()
                let reply=try GalCoreBridge.localReply(provider:"llama",executable:path,
                    model:folder.appendingPathComponent("model.gguf").path,job:job)
                let updated=GalCoreBridge.applyRewrite(gameJSON:game,chapterIndex:job.chapter_index,llmOutput:reply)
                let elapsed=Int(Date().timeIntervalSince(timer)*1000)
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
                let report:[String:Any]=["model_ms":elapsed,"model_lines":job.lines.count,"sample_chapter":job.chapter_index,
                    "text_pages":material.pages.filter{!$0.text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}.count,
                    "chars":material.pages.map{$0.text.unicodeScalars.count}.reduce(0,+),"steps":count,
                    "finished":frame.finished,"extract_ms":Int(before.timeIntervalSince(start)*1000),
                    "generate_ms":Int(stop.timeIntervalSince(before)*1000)]
                try JSONSerialization.data(withJSONObject:report).write(to:folder.appendingPathComponent(name+".stats"))
                try Data(game.utf8).write(to:folder.appendingPathComponent(name+".game"))
                print("TRIAL",name,report)
            } } catch { XCTFail("\(url.lastPathComponent) · \(error.localizedDescription)") }
        }
    }
}
