import Foundation

@main struct Phase4DCompatibilityChecks {
 @MainActor static func main() async throws {
  var count=0
  func check(_ ok:Bool,_ label:String){precondition(ok,label);count+=1}
  let home=UUID(),id=UUID(),room=UUID(),category=UUID(),a=UUID(),b=UUID()
  let zone="America/Los_Angeles"
  let decoder=JSONDecoder();decoder.dateDecodingStrategy = .iso8601
  func decode<T:Decodable>(_ type:T.Type,_ value:Any) throws->T{try decoder.decode(type,from:JSONSerialization.data(withJSONObject:value))}
  let stamp="2026-03-07T20:00:00Z"
  var template:[String:Any] = ["id":id.uuidString,"home_id":home.uuidString,"title":"Invented chore","assignment_mode":"assigned","completion_mode":"everyone","points_value":3,"requires_approval":true,"requires_photo":true,"is_active":true,"created_at":stamp,"updated_at":stamp,"item_type":"chore","room_id":room.uuidString,"category_id":category.uuidString]
  let chore=try decode(ChoreTemplate.self,template)
  try HouseChoreCompatibility.requireChore(chore);count+=1
  try HouseChoreCompatibility.requireSupportedEditor(chore,assignees:[a,b]);count+=1
  template["item_type"]="task";let task=try decode(ChoreTemplate.self,template)
  do{try HouseChoreCompatibility.requireChore(task);preconditionFailure("task editor") }catch{count+=1}
  template.removeValue(forKey:"item_type");let missing=try decode(ChoreTemplate.self,template)
  check(!missing.isHouseChore,"missing type not a chore")
  do{try HouseChoreCompatibility.requireChore(missing);preconditionFailure("missing editor") }catch{count+=1}
  template["item_type"]="future";do{_=try decode(ChoreTemplate.self,template);preconditionFailure("unknown type") }catch{count+=1}
  for timezone in [zone,"Asia/Tokyo","Pacific/Auckland","America/New_York"] {
   for text in ["2026-03-08","2026-11-01","2026-01-01","2026-12-31"] {
    let date=ChoreDateOnlyFormatter.date(from:text,timezone:timezone)!
    check(ChoreDateOnlyFormatter.string(from:date,timezone:timezone)==text,"Home date round trip")
    check(ChoreDateOnlyFormatter.calendar(timezone:timezone).component(.hour,from:date)==0,"midnight in Home")
   }
  }
  check(ChoreDateOnlyFormatter.date(from:"2026-02-30",timezone:zone)==nil,"invalid date denied")
  check(ChoreDateOnlyFormatter.date(from:"2026-3-8",timezone:zone)==nil,"strict date format")
  check(ChoreDateOnlyFormatter.date(from:"2026-03-08",timezone:"invalid")==nil,"invalid zone denied")
  let cal=ChoreDateOnlyFormatter.calendar(timezone:zone)
  let dstStart=ChoreDateOnlyFormatter.date(from:"2026-03-08",timezone:zone)!
  let dstEnd=cal.date(byAdding:.day,value:1,to:dstStart)!
  check(dstEnd.timeIntervalSince(dstStart)==23*3600,"DST forward calendar day")
  let fall=ChoreDateOnlyFormatter.date(from:"2026-11-01",timezone:zone)!
  check(cal.date(byAdding:.day,value:1,to:fall)!.timeIntervalSince(fall)==25*3600,"DST backward calendar day")
  check(Set((0..<7).map{ChoreWeekdayMapping.postgresDow(fromSwiftCalendarWeekday:$0+1)})==Set(0...6),"all weekday mappings")
  let start=ChoreDateOnlyFormatter.date(from:"2026-03-09",timezone:zone)!
  let weekdays=(0..<7).map{cal.date(byAdding:.day,value:$0,to:start)!}.filter{(1...5).contains(ChoreWeekdayMapping.postgresDow(from:$0,calendar:cal))}
  let weekends=(0..<7).map{cal.date(byAdding:.day,value:$0,to:start)!}.filter{[0,6].contains(ChoreWeekdayMapping.postgresDow(from:$0,calendar:cal))}
  check(weekdays.count==5 && weekends.count==2,"Weekdays/Weekends")
  var draft=ChoreTemplateDraft(id:id,homeId:home,title:" Chore ",categoryId:category,roomId:room,assignmentMode:.assigned,completionMode:.everyone,pointsValue:3,requiresApproval:true,requiresPhoto:true,frequency:.weekly,startDate:start,weekdays:[1,2,3,4,5],timezone:zone,assigneeIds:[a,b,a])
  let normalized=try draft.validated()
  check(normalized.requiresPhoto,"photo preserved")
  check(normalized.categoryId==category && normalized.roomId==room,"Room/category retained")
  check(Set(normalized.assigneeIds)==Set([a,b]) && normalized.completionMode == .everyone,"multiple everyone retained")
  let payload=try JSONSerialization.jsonObject(with:JSONEncoder().encode(SaveChoreTemplateRPCParameters(draft:normalized))) as! [String:Any]
  check(payload.count==26 && payload["requested_item_type"]==nil,"legacy 26-parameter contract")
  check(payload["requested_requires_photo"] as? Bool == true,"photo payload")
  check(payload["requested_category_id"] as? String == category.uuidString && payload["requested_room_id"] as? String == room.uuidString,"reference payload")
  check(Set(payload["requested_assignee_ids"] as! [String])==Set([a.uuidString,b.uuidString]),"all assignees serialized")
  check(payload["requested_completion_mode"] as? String == "everyone","everyone serialized")
  check(payload["requested_start_date"] as? String == "2026-03-09","Home day payload")
  var single=normalized;single.assigneeIds=[a];single.completionMode = .single
  check(try single.validated().completionMode == .single,"single retained")
  draft.roomId=nil;check(try draft.validated().roomId==nil,"existing missing room preserved")
  var changed=normalized;changed.weekdays=[0,6]
  check(changed.requiresFutureScheduleEdit(comparedTo:normalized),"schedule edits need separate backend")
  changed=normalized;changed.title="Changed title"
  check(!changed.requiresFutureScheduleEdit(comparedTo:normalized),"metadata-only edit")
  let rule:[String:Any] = ["id":UUID().uuidString,"template_id":id.uuidString,"frequency":"weekly","interval_value":1,"start_date":"2026-03-09","duration_minutes":30,"is_all_day":true,"weekdays":[1,2,3,4,5],"end_type":"never","timezone":zone,"created_at":stamp,"updated_at":stamp]
  let recurrence=try decode(ChoreRecurrenceRule.self,rule)
  check(ChoreDateOnlyFormatter.string(from:recurrence.startDate,timezone:zone)=="2026-03-09","rule decoder uses Home zone")
  let repo=ChoresRepository();repo.template=chore;repo.recurrence=recurrence
  let roomFixtures = [(room, "Stairs", "other"), (UUID(), "Upstairs Hallway", "other"),
                      (UUID(), "Craft Corner", "other"), (UUID(), "Alex's Bedroom", "bedroom"),
                      (UUID(), "Guest Bathroom", "bathroom")]
  repo.rooms = try roomFixtures.map { roomID, name, type in
   try decode(ChoreRoom.self, ["id":roomID.uuidString, "home_id":home.uuidString,
                             "name":name, "room_type":type, "sort_order":0,
                             "created_at":stamp, "updated_at":stamp])
  }
  for (roomID, name, type) in roomFixtures {
   let stored = repo.rooms.first { $0.id == roomID }
   check(stored?.name == name, "stored room name preserved for \(name)")
   check(stored?.roomType?.rawValue == type && stored?.homeId == home, "room classification and home preserved for \(name)")
  }
  repo.people=try [a,b].map{try decode(ChoreTemplateAssignee.self,["template_id":id.uuidString,"user_id":$0.uuidString,"created_at":stamp])}
  for (frequency, expectedFrequency, interval) in [(QuickSetupFrequency.weekly, ChoreFrequency.weekly, 1), (.everyTwoWeeks, .weekly, 2), (.monthly, .monthly, 1)] {
   check(frequency.weekdays(for:.wednesday,timezone:zone) == [3],"room Wednesday replaces exact weekday set")
   check(frequency.choreFrequency == expectedFrequency && frequency.intervalValue == interval,"room default preserves recurrence frequency and interval")
  }
  // Four-week compatibility: actual editor, validation and save DTO, with an inert repository.
  check(ChoreFrequency.monthly.rawValue == "monthly" && ChoreFrequency.monthly.displayName == "Every 4 Weeks", "database enum and four-week label")
  check(ChoreRecurrenceOption.monthly.usesWeekdays && !ChoreRecurrenceOption.monthly.usesDayOfMonth, "four-week editor uses weekday selector")
  check(ChoreRecurrenceOption.everySixMonths.title == "Every 24 Weeks" && ChoreRecurrenceOption.everySixMonths.usesWeekdays, "interval six has accurate label and controls")
  for interval in [1,2,6] {
   var monthlyRule = rule
   monthlyRule["frequency"] = "monthly"; monthlyRule["interval_value"] = interval
   monthlyRule["weekdays"] = [3,5]
   repo.recurrence = try decode(ChoreRecurrenceRule.self,monthlyRule)
   try HouseChoreCompatibility.requireSupportedRecurrence(repo.recurrence!)
   let monthlyEditor = ChoreEditorViewModel(repository:repo)
   monthlyEditor.updateMembers([.init(userId:a,displayName:"A"),.init(userId:b,displayName:"B")])
   await monthlyEditor.configure(homeId:home,timezone:zone,mode:.edit(id))
   check(monthlyEditor.weekdays == [3,5] && monthlyEditor.canSave,"saved monthly weekdays load")
   check(monthlyEditor.calendarSummary.contains("every \(interval * 4) weeks"),"interval summary uses weeks")
   monthlyEditor.title = "Unrelated edit"
   await monthlyEditor.save(currentRole:.admin)
   let saved = repo.saved.last!
   check(saved.frequency == .monthly && saved.intervalValue == interval && saved.weekdays == [3,5],"unrelated edit preserves frequency interval weekdays")
   let wire = try JSONSerialization.jsonObject(with: JSONEncoder().encode(SaveChoreTemplateRPCParameters(draft:saved))) as! [String:Any]
   check(wire["requested_frequency"] as? String == "monthly" && wire["requested_weekdays"] as? [Int] == [3,5] && wire["requested_day_of_month"] is NSNull,"monthly payload carries weekdays and no month day")
   let replacementEditor = ChoreEditorViewModel(repository:repo)
   replacementEditor.updateMembers([.init(userId:a,displayName:"A"),.init(userId:b,displayName:"B")])
   await replacementEditor.configure(homeId:home,timezone:zone,mode:.edit(id))
   replacementEditor.weekdays = [3]
   check(replacementEditor.canSave,"monthly weekday replacement supported")
   await replacementEditor.save(currentRole:.admin)
   check(repo.saved.last?.weekdays == [3] && repo.saved.last?.frequency == .monthly,"Wednesday replaces old days and retains four-week recurrence")
  }
  var legacyMonthly = rule
  legacyMonthly["frequency"] = "monthly";legacyMonthly["weekdays"] = [];legacyMonthly["day_of_month"] = 12
  repo.recurrence = try decode(ChoreRecurrenceRule.self,legacyMonthly)
  let legacyEditor = ChoreEditorViewModel(repository:repo)
  legacyEditor.updateMembers([.init(userId:a,displayName:"A"),.init(userId:b,displayName:"B")])
  await legacyEditor.configure(homeId:home,timezone:zone,mode:.edit(id))
  check(!legacyEditor.canSave && legacyEditor.weekdays.isEmpty,"legacy monthly prompts for weekday")
  legacyEditor.toggleWeekday(3)
  check(legacyEditor.canSave,"legacy monthly editable after explicit Wednesday selection")
  await legacyEditor.save(currentRole:.admin)
  check(repo.saved.last?.weekdays == [3] && repo.saved.last?.dayOfMonth == nil,"legacy save uses Wednesday and clears obsolete day")
  repo.saved = [];repo.recurrence = recurrence
  let editor=ChoreEditorViewModel(repository:repo)
  editor.updateMembers([.init(userId:a,displayName:"A"),.init(userId:b,displayName:"B")])
  await editor.configure(homeId:home,timezone:zone,mode:.edit(id))
  check(editor.canSave,"supported existing editor loads")
  check(editor.selectedRoomId == room, "existing chore keeps Stairs room ID")
  check(editor.activeRooms.first { $0.id == editor.selectedRoomId }?.name == "Stairs", "editor resolves Other-type room by ID to Stairs")
  check(Set(editor.activeRooms.map(\.name)) == Set(roomFixtures.map { $0.1 }), "room picker retains every custom name")
  repo.rooms.reverse()
  await editor.loadRooms(homeId: home, defaultLegacyRoomToOther: false)
  check(editor.selectedRoomId == room && editor.activeRooms.first { $0.id == room }?.name == "Stairs", "refresh and reordering preserve assigned room and name")
  let loadedWeekdays = editor.weekdays
  editor.weekdays = []
  editor.toggleWeekday(1)
  check(editor.weekdays == [1],"weekday single selection")
  editor.toggleWeekday(3)
  check(editor.weekdays == [1,3],"weekday multiple selection")
  editor.toggleWeekday(1)
  check(editor.weekdays == [3],"weekday deselection retains other days")
  editor.toggleWeekday(3)
  check(editor.weekdays.isEmpty,"weekday final deselection")
  check(repo.saved.isEmpty && repo.generations == 0,"weekday taps never persist or generate")
  editor.weekdays = loadedWeekdays
  editor.title="Metadata edit";await editor.save(currentRole:.admin)
  check(repo.saved.count==1,"actual editor save invoked once")
  let saved=repo.saved[0]
  check(saved.requiresPhoto && saved.roomId==room && saved.categoryId==category,"actual editor hidden fields preserved")
  check(Set(saved.assigneeIds)==Set([a,b]) && saved.completionMode == .everyone,"actual editor assignees/everyone")
  check(saved.startDate==recurrence.startDate && saved.weekdays==Set(recurrence.weekdays),"actual editor recurrence round trip")
  check(repo.generations==0,"metadata edit no future replacement/generation")
  check(editor.saveErrorMessage == nil,"successful load/save clears validation-only message")
  var roomless=template;roomless["item_type"]="chore";roomless.removeValue(forKey:"room_id")
  repo.template=try decode(ChoreTemplate.self,roomless)
  let roomlessEditor=ChoreEditorViewModel(repository:repo)
  roomlessEditor.updateMembers([.init(userId:a,displayName:"A"),.init(userId:b,displayName:"B")])
  await roomlessEditor.configure(homeId:home,timezone:zone,mode:.edit(id))
  await roomlessEditor.save(currentRole:.admin)
  check(repo.saved.last?.roomId==nil && repo.saved.last?.categoryId==category,"actual editor never substitutes Other for missing room")
  let savedBeforeBlocked=repo.saved.count
  var unsupported=roomless;unsupported["completion_mode"]="single"
  repo.template=try decode(ChoreTemplate.self,unsupported)
  let unsafeEditor=ChoreEditorViewModel(repository:repo)
  await unsafeEditor.configure(homeId:home,timezone:zone,mode:.edit(id))
  check(!unsafeEditor.canSave,"unsupported completion semantics denied rather than rewritten")
  editor.updateMembers([]);check(editor.assigneeIds==Set([a,b]) && !editor.canSave,"member removal never silently drops assignment")
  editor.updateMembers([.init(userId:a,displayName:"A"),.init(userId:b,displayName:"B")]);editor.weekdays=[0,6]
  check(!editor.canSave,"future edit blocked in actual editor")
  await editor.save(currentRole:.admin);check(repo.saved.count==savedBeforeBlocked,"future edit never reaches save")
  await editor.deleteChore(currentRole:.admin);check(repo.retires==0,"retirement no server mutation")
  repo.template=task
  let taskEditor=ChoreEditorViewModel(repository:repo);await taskEditor.configure(homeId:home,timezone:zone,mode:.edit(id))
  check(!taskEditor.canSave,"task cannot open legacy editor")
  repo.template=chore
  let originalZoneEditor=ChoreEditorViewModel(repository:repo)
  await originalZoneEditor.configure(homeId:home,timezone:"Asia/Tokyo",mode:.edit(id))
  check(originalZoneEditor.calendarForEditing.timeZone.identifier==zone,"date picker and stored recurrence keep the same authoritative zone")
  let invalidZoneEditor=ChoreEditorViewModel(repository:repo)
  await invalidZoneEditor.configure(homeId:home,timezone:"invalid",mode:.add)
  check(!invalidZoneEditor.canSave,"invalid Home zone never falls back to device timezone")
  let mirror=ChoreCalendarSyncService(choresRepository:repo)
  check(try await mirror.syncMissingCalendarEvents(homeId:home,occurrences:[]).isEmpty,"mirror no writes")
  check(CalendarService.deletes==0,"no Calendar deletion")
  let occurrence=try decode(ChoreOccurrence.self,["id":UUID().uuidString,"home_id":home.uuidString,"template_id":id.uuidString,"scheduled_key":"2026-03-09","title_snapshot":"Synthetic","assignment_mode":"assigned","completion_mode":"everyone","points_value_snapshot":3,"requires_approval_snapshot":false,"requires_photo_snapshot":false,"due_at":"2026-03-09T07:00:00Z","end_at":"2026-03-10T07:00:00Z","due_local_date":"2026-03-09","is_all_day":true,"status":"not_started","created_by":a.uuidString,"created_at":stamp,"updated_at":stamp])
  for _ in 0..<2 {
   let unchanged=try await mirror.syncMissingCalendarEvents(homeId:home,occurrences:[occurrence])
   check(unchanged.map(\.id)==[occurrence.id],"nonempty retry has no duplicate/orphan Calendar write")
  }
  do { _=try await mirror.rescheduleOccurrence(occurrenceId:occurrence.id,dueAt:occurrence.dueAt,endAt:occurrence.endAt,dueLocalDate:occurrence.dueLocalDate,dueTime:nil,isAllDay:true,timezone:zone);preconditionFailure("unsupported mirror reschedule") } catch {count+=1}
  check(CalendarService.deletes==0,"failed mirror reschedule leaves Calendar unchanged")
  let types=["chore_earned","admin_adjustment","reward_redemption","reward_refund","task_earned","task_reversal"]
  let points=[2,10,-7,7,3,-3]
  let rows=zip(types,points).map{type,points in ["id":UUID().uuidString,"home_id":home.uuidString,"user_id":a.uuidString,"transaction_type":type,"points":points,"created_at":stamp] as [String:Any]}
  let ledger=try decode([ChorePointTransaction].self,rows)
  check(ledger.count==6,"mixed actual transaction decoder")
  check(ledger.reduce(0){$0+$1.pointsDelta}==12,"server deltas unchanged")
  check(ledger[4].transactionType == .taskEarned && ledger[5].transactionType == .taskReversal,"Task types supported")
  check(!ChoreTemplateDraft(homeId:home,title:"New",roomId:room,startDate:start,timezone:zone,assigneeIds:[a]).requiresPhoto,"new photo default OFF")
  var unsupportedRule=rule;unsupportedRule["occurrence_count"]=4
  let noncanonical=try decode(ChoreRecurrenceRule.self,unsupportedRule)
  do { try HouseChoreCompatibility.requireSupportedRecurrence(noncanonical);preconditionFailure("inactive hidden recurrence field") } catch {count+=1}
  var timedRule=rule;timedRule["is_all_day"]=false;timedRule["due_time"]="12:34:56"
  repo.template=chore;repo.recurrence=try decode(ChoreRecurrenceRule.self,timedRule)
  let timedEditor=ChoreEditorViewModel(repository:repo)
  timedEditor.updateMembers([.init(userId:a,displayName:"A"),.init(userId:b,displayName:"B")])
  await timedEditor.configure(homeId:home,timezone:zone,mode:.edit(id))
  check(timedEditor.canSave,"canonical timed record remains editable")
  timedEditor.title="Timed metadata";await timedEditor.save(currentRole:.admin)
  check(repo.saved.last?.dueTime?.rawValue=="12:34:56","metadata edit preserves seconds in recurrence time")
  let taskOccurrenceID=UUID()
  let history=try decode([ChoreHistoryActivity].self,[
   ["activity_id":"house","activity_type":"chore_started","title":"House","occurred_at":stamp,"occurrence_id":occurrence.id.uuidString],
   ["activity_id":"task","activity_type":"chore_started","title":"Task","occurred_at":stamp,"occurrence_id":taskOccurrenceID.uuidString],
   ["activity_id":"financial","activity_type":"points_adjustment","title":"Adjustment","occurred_at":stamp,"points_delta":3]
  ])
  let historyPage=HouseChoreCompatibility.historyPage(history,visibleOccurrenceIDs:[occurrence.id])
  check(historyPage.activities.map(\.id)==["house","financial"],"history excludes Task occurrences and retains financial history")
  check(historyPage.scannedCount==3,"filtered history retains raw server page count")
  check(HouseChoreCompatibility.historyPage(history,visibleOccurrenceIDs:[]).activities.map(\.id)==["financial"],"unknown occurrence never treated as House Chore")
  let creationRepo = ChoresRepository()
  creationRepo.rooms = repo.rooms
  let newEditor = ChoreEditorViewModel(repository: creationRepo)
  newEditor.updateMembers([.init(userId:a,displayName:"A")])
  await newEditor.configure(homeId:home,timezone:zone,mode:.add)
  newEditor.title = "Synthetic hallway chore"
  newEditor.selectedRoomId = roomFixtures[1].0
  newEditor.assigneeIds = [a]
  check(newEditor.canSave, "new chore with custom Other room can save")
  await newEditor.save(currentRole:.admin)
  check(creationRepo.saved.count == 1 && creationRepo.saved.first?.roomId == roomFixtures[1].0, "creation retains selected room ID in existing draft save")
  check(newEditor.activeRooms.first { $0.id == newEditor.selectedRoomId }?.name == "Upstairs Hallway", "new chore immediately retains custom room display name")
  await newEditor.loadRooms(homeId:home,defaultLegacyRoomToOther:false)
  check(newEditor.activeRooms.first { $0.id == newEditor.selectedRoomId }?.name == "Upstairs Hallway", "new room display survives refresh")
  print("PASS: \(count) Phase 4D production-model/editor/calendar/ledger/date assertions (\(CommandLine.arguments.last ?? "")); offline only")
 }
}
