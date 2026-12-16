using System;
using System.Collections.Generic;
using A=Godot.Collections.Array;
using D=Godot.Collections.Dictionary;

public partial class PopulationState
{
    private const int DaysPerYear=12;
    private double _retirementAge=55;
    private bool CanWork(Person p)=>p.Age>=_workingAge&&p.Age<_retirementAge;

    // The caller already aged and matched the population. Never credit time again.
    public A AdvanceServiceLife(D rules,D seats)
    {
        double retirement=Num(rules,"retirement_age_years"),death=Num(rules,"death_age_years");
        if(!double.IsFinite(retirement)||retirement<=_workingAge||!double.IsFinite(death)||death<=retirement)
            throw new ArgumentException("Invalid service ages");
        int[] years=Ints(rules["study_years"]);
        double university=Num(rules,"university_probability");
        if(years.Length!=4||Array.Exists(years,n=>n<1||n>int.MaxValue/DaysPerYear)||!double.IsFinite(university)||university<0||university>1)
            throw new ArgumentException("Invalid education policy");
        int waitYears=Int(rules,"max_wait_years");
        if(waitYears<1||waitYears>int.MaxValue/DaysPerYear)throw new ArgumentException("Invalid school waiting period");
        var deaths=new A();
        RemoveDeaths(p=>p.Age>=death,deaths);
        bool agePolicyChanged=_retirementAge!=retirement;
        _retirementAge=retirement;
        AdvanceResidents(years,waitYears*DaysPerYear,university,seats,agePolicyChanged);
        return deaths;
    }

    private void AdvanceResidents(int[] years,int waitLimit,double university,D seats,bool agePolicyChanged)
    {
        var remaining=new int[5];
        for(int i=1;i<=4;i++)if(seats.TryGetValue(i,out var places))remaining[i]=places.AsInt32();
        int ChooseDegree()=>university>=1||_rng.Randf()<university?4:3;
        bool refresh=agePolicyChanged;
        void Attend(Person p)
        {
            int stage=p.EducationTarget;
            if(remaining[stage]<=0)
            {
                bool interrupted=p.EducationDays>0&&p.EducationWaitDays==0;
                if(++p.EducationWaitDays>=waitLimit)
                {
                    p.EducationEnded=true;
                    p.EducationTarget=p.EducationDays=p.EducationWaitDays=0;
                }
                if(interrupted)UpdateHappiness(p);
                return;
            }
            bool entering=p.EducationDays==0||p.EducationWaitDays>0;
            remaining[stage]--;p.EducationWaitDays=0;p.EducationDays++;
            if(entering)UpdateHappiness(p);
            if(p.EducationDays<years[stage-1]*DaysPerYear||p.Age+1e-8<_educationMinAges[stage])return;
            Graduate(p,stage);refresh=true;
            if(stage==2)p.EducationTarget=ChooseDegree();
        }
        // Incumbents first. Keep stable population order within both queues.
        var applicants=new List<Person>();
        foreach(var p in _people)
        {
            if(agePolicyChanged)UpdateHappiness(p);
            if(p.Age>=_retirementAge)
            {
                if(p.Work>=0||LaborExternal(p)){ReleaseJob(p);refresh=true;}
                continue;
            }
            if(p.Origin!="local"||p.EducationEnded||p.Education>=3||_laborHouseholdHomes.GetValueOrDefault(p.Household,-1)<0)continue;
            if(p.EducationTarget==0&&p.Education==2)p.EducationTarget=ChooseDegree();
            int stage=p.EducationTarget!=0?p.EducationTarget:p.Education+1;
            // Count full days after admission, not the day ending at the entry birthday.
            double entry=_educationMinAges[stage]-years[stage-1];
            if(p.Age+1e-8<entry+1.0/DaysPerYear)continue;
            p.EducationTarget=stage;
            if(p.EducationDays>0&&p.EducationWaitDays==0)Attend(p);else applicants.Add(p);
        }
        foreach(var p in applicants)Attend(p);
        if(refresh)RefreshLifeState();
    }

    private void Graduate(Person p,int stage)
    {
        p.Education=stage;p.EducationTarget=0;p.EducationDays=0;
        if((p.Work!=-1&&Math.Abs(stage-p.Stage)>1)||(_laborOutbound.TryGetValue(p.Id,out var job)&&Math.Abs(stage-job.Stage)>1))
            ReleaseJob(p);
        else UpdateHappiness(p);
    }

    // A missing address is temporary; a former resident has no pending treatment.
    public long PatientHome(long personId)
    {
        foreach(var person in _people)
            if(person.Id==personId)return _laborHouseholdHomes.GetValueOrDefault(person.Household,-1);
        return -2;
    }

    public bool RemoveServicePatient(long personId)=>RemoveDeaths(p=>p.Id==personId,null);

    // Stable compaction, including simultaneous deaths in the same household.
    // Death is not emigration: do not update the tax/moving departure counters.
    private bool RemoveDeaths(Predicate<Person> died,A? events)
    {
        var empty=new HashSet<long>();
        int removed=_people.RemoveAll(p=>
        {
            if(!died(p))return false;
            events?.Add(new D{["person_id"]=p.Id,["building_id"]=_laborHouseholdHomes.GetValueOrDefault(p.Household,-1)});
            ReleaseJob(p);
            if(_happinessGroups!=null)ApplyHappiness(p.Happiness,-1);
            var family=_families[p.Household];family.Remove(p);
            if(family.Count==0){_families.Remove(p.Household);empty.Add(p.Household);}
            return true;
        });
        if(removed==0)return false;
        if(empty.Count>0)
        {
            _households.RemoveAll(h=>
            {
                if(!empty.Contains(h.Id))return false;
                Move(h,-1);ForgetHousehold(h);return true;
            });
            _housingNeedsReconcile=true;
        }
        _cohortEnd=-1;RefreshLifeState();return true;
    }

    private void RefreshLifeState()
    {
        _laborCursors.Clear();InvalidateManagedSnapshots();
        if(_finances.Count>0||_financeSummary!=null)RebuildFinanceFactors();
    }

    public A ServiceResidents()
    {
        var residents=new A();
        foreach(var p in _people)
        {
            long home=_laborHouseholdHomes.GetValueOrDefault(p.Household,-1);
            if(home<0)continue;
            residents.Add(new D{["person_id"]=p.Id,["building_id"]=home,["age"]=p.Age,
                ["unemployed"]=CanWork(p)&&p.Work==-1&&!LaborExternal(p)});
        }
        return residents;
    }
}