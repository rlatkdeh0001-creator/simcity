extends SceneTree

const Core = preload("res://simulation/PopulationCore.cs")
const RULES = "res://data/service_life.json"
var checks := 0
var failures := 0

func check(ok: bool, message: String):
 checks += 1
 if not ok:
  failures += 1
  printerr("FAIL: ", message)

func population(homes: Array):
 var p = Core.new()
 p.Initialize(42)
 p.Configure(JSON.parse_string(FileAccess.get_file_as_string("res://core/population_config.json")))
 p.ImportState([], homes, {})
 return p

func retirement():
 var p = population([{"id":1,"home_id":10},{"id":2,"home_id":-1}])
 p.AddPerson(1, 0, 54.99, "immigrant")
 p.AddPerson(1, 0, 55.0, "immigrant")
 p.AddPerson(1, 0, 17.99, "local")
 p.AddPerson(1, 4, 18.0, "immigrant")
 p.AddPerson(2, 0, 40.0, "immigrant")
 p.SyncPacked(PackedInt64Array([10,0,2,1,20,1,2,1]))
 p.MatchJobs()
 check(p.Stats().employed == 3 and p.LaborDemandDiagnostics().eligible == 3, "55 is excluded from jobs and labor demand")
 check(p.ExportState().people[1].workplace_id == -1, "retired resident cannot occupy a job")
 check(p.has_method("ServiceResidents"), "housed resident roster exposed")
 if not p.has_method("ServiceResidents"): return
 p.SyncPacked(PackedInt64Array([20,1,2,1]))
 check(p.ServiceResidents().is_empty(), "no service roster for displaced households")
 p.SyncPacked(PackedInt64Array([10,0,2,1,20,1,2,1]))
 p.MatchJobs()
 var rows: Array = p.ServiceResidents()
 check(rows.size() == 5 and rows[0] == {"person_id":1,"building_id":10,"age":54.99,"unemployed":false}, "housed roster has stable IDs and ages")
 check(not rows[1].unemployed and not rows[2].unemployed, "retirees and children are not unemployed")
 p.ConfigureLaborPolicy({"enabled":true})
 p.PrepareLaborWorld([], [])
 var plan: Dictionary = p.ApplyLaborCommutingPlan([], [{"person_id":2,"stage":0,"neighbor_id":"n"}])
 check(plan.rejected_outbound == 1 and p.GetLaborCommutingContext().unemployed.is_empty(), "no external employment or search at retirement")

func retirement_transition():
 var p = population([{"id":1,"home_id":10},{"id":2,"home_id":10}])
 var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RULES))
 var buildings := PackedInt64Array([10,0,2,1,20,1,2,1])
 p.AddPerson(1, 0, 54.99, "immigrant")
 p.AddPerson(2, 0, 53.99, "immigrant")
 p.SyncPacked(buildings)
 p.MatchJobs()
 check(p.WorkplaceInfo(20).filled[0] == 2, "incumbent workers before retirement")
 p.AdvancePacked(86400.0, buildings)
 p.AdvanceServiceLife(rules, {})
 check(p.WorkplaceInfo(20).filled[0] == 1 and p.GetHouseholdTaxBasis(1) == 0, "retirement releases the incumbent and wage even before rematching")
 rules.retirement_age_years = 54
 p.AdvanceServiceLife(rules, {})
 p.MatchJobs()
 check(p.WorkplaceInfo(20).filled[0] == 0 and p.LaborDemandDiagnostics().eligible == 0, "policy change retires remaining worker without rehiring")

func mortality():
 var p = population([{"id":1,"home_id":10},{"id":2,"home_id":10}])
 p.AddPerson(1, 1, 59.99, "immigrant")
 p.AddPerson(1, 1, 60.0, "immigrant")
 p.AddPerson(2, 0, 35.0, "immigrant")
 p.EnableGeometryTransport(PackedInt64Array([10,0,2,1,20,1,2,1]))
 p.SyncManaged()
 p.MatchJobs()
 p.GetHouseholdFinances(2)
 check(p.StatsManaged().population == 3 and p.LaborDemandDiagnostics().vacant_household_units == 0, "fixture warms full house and managed view")
 var score = preload("res://simulation/HappinessCore.cs").new()
 score.BindPopulation(p)
 score.SetWorld([{"id":10,"zone":"residential","road":0,"position":Vector2.ZERO,"level":1,"power":true,"water":true}], [], PackedFloat64Array([0,0,0,200,0]))
 check(score.Preview(10).factors.money == 20, "only working-age residents count in employment score")
 check(p.has_method("AdvanceServiceLife") and FileAccess.file_exists(RULES), "daily natural mortality policy available")
 check(p.has_method("RemoveServicePatient"), "untreated death API available")
 if not p.has_method("AdvanceServiceLife") or not p.has_method("RemoveServicePatient"): return
 var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RULES))
 var deaths: Array = p.AdvanceServiceLife(rules, {})
 check(deaths == [{"person_id":2,"building_id":10}] and p.StatsManaged().population == 2, "death at exactly 60 retains address and surviving family")
 check(p.AdvanceServiceLife(rules, {}).is_empty() and p.Stats().households == 2, "no duplicate death or deletion of occupied household")
 check(p.RemoveServicePatient(3) and not p.RemoveServicePatient(3), "untreated patient dies exactly once")
 check(p.StatsManaged() == {"population":1,"households":1,"employed":0,"unemployed":0}, "vacate last member's household and refresh publication")
 check(p.WorkplaceInfo(20).filled == [0,0,0,0,0] and p.GetHouseholdTaxBasis(2) == 0, "death frees local job and removes wage basis")
 check(p.LaborDemandDiagnostics().vacant_household_units == 1 and not p.ExportCityCheckpoint().tax_policy.household_finances.has(2), "vacancy restored, no orphaned finances")
 check(score.Preview(10).factors.money == -10, "death removes cached employment happiness")
 p.AddPerson(1, 2, 30.0, "immigrant")
 p.ConfigureLaborPolicy({"enabled":true})
 p.PrepareLaborWorld([], [])
 check(p.ServiceResidents().back().unemployed, "job seeker on service roster")
 p.ApplyLaborCommutingPlan([], [{"person_id":4,"stage":1,"neighbor_id":"n"}])
 check(not p.ServiceResidents().back().unemployed and p.RemoveServicePatient(4) and p.ExportLaborPolicyState().outbound.is_empty(), "death removes external employment")
 rules.death_age_years = 59
 check(p.AdvanceServiceLife(rules, {}).size() == 1 and p.Stats().population == 0, "death threshold is data driven")

func graduation():
 var p = population([{"id":1,"home_id":10}])
 var university: Dictionary = p.AddPerson(1, 2, 22.0, "local")
 var college: Dictionary = p.AddPerson(1, 2, 22.0, "local")
 var junior: Dictionary = p.AddPerson(1, 2, 21.99, "local")
 check(not p.CompleteEducation(junior.id, 4), "university needs minimum age")
 check(p.CompleteEducation(university.id, 4), "high school can lead directly to university")
 check(p.CompleteEducation(college.id, 3) and not p.CompleteEducation(college.id, 4), "technical college is a terminal alternative")

func school_days(p, rules: Dictionary, seats: Dictionary, days: int):
 var buildings := PackedInt64Array([10,0,2,1,20,1,2,1])
 for i in days:
  p.AdvancePacked(86400.0, buildings)
  p.MatchJobs()
  p.AdvanceServiceLife(rules, seats)

func student(p) -> Dictionary:
 return p.ExportState().people[0]

func timeline():
 var p = population([{"id":1,"home_id":10}])
 var config: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://core/population_config.json"))
 config.birth_probability_per_household_day = 0.0
 config.households_per_2x2 = 1
 config.commercial_jobs = [1,0,1,1,0]
 p.Configure(config)
 p.AddPerson(1, 0, 0.0, "local")
 p.AddPerson(1, 0, 25.0, "immigrant")
 var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RULES))
 var seats := {1:1, 2:1, 3:1, 4:1}
 school_days(p, rules, seats, 6 * 12)
 check(student(p).get("education_days", 0) == 0, "before the first full school day there is no credit")
 school_days(p, rules, seats, 6 * 12 - 1)
 check(student(p).education == 0 and student(p).get("education_days") == 71, "six full school years required")
 school_days(p, rules, seats, 1)
 check(student(p).education == 1, "elementary diploma at 12")
 school_days(p, rules, seats, 3 * 12)
 check(student(p).get("education_days", 0) == 0, "no high school seat consumed before age 15")
 school_days(p, rules, seats, 3 * 12 - 1)
 check(student(p).education == 1 and student(p).get("education_days") == 35, "three full high school years required")
 rules.university_probability = 1.0
 school_days(p, rules, seats, 1)
 check(student(p).education == 2 and student(p).get("education_target") == 4, "choose university at high school graduation")
 rules.university_probability = 0.0
 school_days(p, rules, seats, 2 * 12)
 check(student(p).education == 2 and student(p).get("education_days") == 24, "university student does not gain a technical college diploma")
 var saved: Dictionary = p.ExportCityCheckpoint()
 p.ImportState(saved.people, saved.households, saved.workplaces)
 school_days(p, rules, seats, 2 * 12 - 1)
 check(student(p).education == 2 and student(p).get("education_days") == 47 and student(p).job_stage == 2, "mid-course restore keeps choice, attendance and previous job")
 school_days(p, rules, seats, 1)
 check(student(p).education == 4 and student(p).job_stage != 2, "four-year direct university completion releases incompatible job")
 check(p.ExportState().people[1].education == 0, "immigrant adults keep their assigned education")
 var college = population([{"id":1,"home_id":10}])
 college.Configure(config)
 college.AddPerson(1, 2, 18.0, "local")
 school_days(college, rules, seats, 2 * 12 - 1)
 check(student(college).education == 2 and student(college).get("education_target") == 3, "technical college needs two full years")
 school_days(college, rules, seats, 1)
 check(student(college).education == 3, "technical college diploma at 20")
 school_days(college, rules, seats, 4 * 12)
 check(student(college).education == 3, "technical graduates do not later earn a university degree")

func capacity():
 var p = population([{"id":1,"home_id":10}])
 var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RULES))
 p.AddPerson(1, 0, 5.0, "local")
 p.AddPerson(1, 0, 7.0, "local")
 p.AdvanceServiceLife(rules, {1:1})
 var save: Dictionary = p.ExportCityCheckpoint()
 save.people[0].age_years = 7.0
 p.ImportState(save.people, save.households, save.workplaces)
 for day in 23: p.AdvanceServiceLife(rules, {1:1})
 save = p.ExportCityCheckpoint()
 check(save.people[1].get("education_days") == 24 and student(p).get("education_wait_days") == 23, "one actual seat, incumbent retained before new arrivals after restore")
 p.ImportState(save.people, save.households, save.workplaces)
 p.AdvanceServiceLife(rules, {1:2})
 check(student(p).get("education_days") == 1 and student(p).get("education_wait_days") == 0, "a place before two years clears the streak")
 p.ImportState(save.people, save.households, save.workplaces)
 p.AdvanceServiceLife(rules, {1:1})
 check(student(p).get("education_ended", false), "two full years without a place permanently ends education")
 save = p.ExportCityCheckpoint()
 p.ImportState(save.people, save.households, save.workplaces)
 for day in 72: p.AdvanceServiceLife(rules, {1:2})
 check(student(p).get("education_ended", false) and student(p).education == 0 and student(p).get("education_days") == 0, "permanent dropout survives save and reopened seats")
 save = p.ExportCityCheckpoint()
 save.people[0].age_years = 16.0
 p.ImportState(save.people, save.households, save.workplaces)
 check(not p.CompleteEducation(1, 1), "a delayed manual completion cannot bypass dropout")
 var q = population([{"id":1,"home_id":10}])
 q.AddPerson(1, 2, 18.5, "local")
 rules.university_probability = 1.0
 q.AdvanceServiceLife(rules, {3:10,4:1})
 rules.university_probability = 0.0
 for day in 24: q.AdvanceServiceLife(rules, {3:10})
 check(student(q).get("education_ended", false) and student(q).education == 2, "loss of university seats cannot reroute a student to college")

func education_happiness():
 var p = population([{"id":1,"home_id":10}])
 var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(RULES))
 rules.university_probability = 1.0
 p.AddPerson(1, 2, 18.5, "local")
 var score = preload("res://simulation/HappinessCore.cs").new()
 score.BindPopulation(p)
 score.SetWorld([{"id":10,"zone":"residential","road":0,"position":Vector2.ZERO,"level":1,"power":true,"water":true}],
  [{"id":20,"kind":"education","school_stage":3,"capacity":1,"position":Vector2(100,0),"road":0}], PackedFloat64Array([0,0,0,200,0]))
 p.AdvanceServiceLife(rules, {4:1})
 score.Tick(48, PackedInt64Array())
 check(score.Preview(10).factors.education == 10, "university enrollee counts toward university happiness, not age-based college demand")
 p.AdvanceServiceLife(rules, {})
 check(score.Preview(10).factors.education == 0, "interrupted attendance no longer consumes a seat in the cached score")
 p.AdvanceServiceLife(rules, {4:1})
 check(score.Preview(10).factors.education == 10, "returning to class restores education membership")

func _initialize():
 retirement()
 retirement_transition()
 mortality()
 graduation()
 timeline()
 capacity()
 education_happiness()
 print("F3 life: ", checks, " checks, ", failures, " failures")
 quit(1 if failures else 0)
