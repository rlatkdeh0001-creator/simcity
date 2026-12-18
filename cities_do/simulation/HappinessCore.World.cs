using System;
using System.Collections.Generic;
using System.Linq;
using Godot;
using A=Godot.Collections.Array;
using D=Godot.Collections.Dictionary;

public partial class HappinessCore
{
    private sealed class Building
    {
        internal long Id,Road;internal int Level;internal string Zone="";
        internal Vector2 Position;internal Vector2[] Polygon=System.Array.Empty<Vector2>();
        internal bool Power,Water,Noise;internal int LandmarkBonus;internal HappinessPeople Fixture=EmptyPeople;
    }
    private sealed class Facility
    {
        internal long Id,Road;internal string Kind="";internal int School;
        internal double Capacity;internal Vector2 Position;internal Vector2[] Polygon=System.Array.Empty<Vector2>();
    }
    private sealed class State
    {
        internal bool Initialized,Pending;internal int Level;internal double Actual,Target,Housing;internal double? Since;
        internal OutageEpisode? Outage;
        // Only the part of the penalty above the zero floor is refundable.
        internal double GarbageCredit;
        // Late repair can end the outage while the home is still below retention.
        internal bool OutageRecovery;
        internal required D Factors;
    }
    // Provisional outage policy, in accepted game seconds (not real time or day number).
    private const double GameDaySeconds=86400, OutageLossPerDay=20;
    private readonly record struct OutageEpisode(double Started,double SavedActual)
    {
        internal double ActualAt(double time)=>Math.Max(0,SavedActual-OutageLossPerDay*Math.Max(0,time-Started)/GameDaySeconds);
    }
    private static D WithOutage(D row,OutageEpisode? outage)
    {
        if(outage is { } active){row["outage_since"]=active.Started;row["pre_outage_actual"]=active.SavedActual;}
        return row;
    }
    private readonly record struct Edge(int A,int B,long Road,Vector2 Start,Vector2 End,double Length);
    private readonly record struct Anchor(int Edge,double FromStart);
    private readonly Dictionary<long,Building> _buildings=new();
    // SetWorld input is visible to Preview immediately, but may not enter historical
    // day decisions before the next accepted tick. Only changed surviving IDs enter this journal.
    private Dictionary<long,(bool Power,bool Water)>? _priorWorldSupplies;
    private readonly List<Building>[] _buckets=Enumerable.Range(0,75).Select(_=>new List<Building>()).ToArray();
    private readonly Dictionary<long,Facility> _facilities=new();
    private readonly Dictionary<long,State> _states=new();
    // No factor dictionary is modified in-place. Inspect/export duplicate it,
    // and the first score replaces this per-core empty placeholder wholesale.
    private readonly D _emptyFactors=new();
    private static readonly System.Collections.Immutable.ImmutableArray<int> NoStudents=System.Collections.Immutable.ImmutableArray.Create(0,0,0,0);
    private static readonly HappinessPeople EmptyPeople=new(0,0,0,NoStudents);
    private readonly List<Edge> _edges=new();
    private readonly List<List<(int Node,double Cost)>> _graph=new();
    private readonly Dictionary<long,(Anchor Anchor,double[] Costs)> _routes=new();
    private readonly Dictionary<(long Building,string Kind,int School),long> _assignments=new();
    private IReadOnlyDictionary<long,HappinessPeople> _groups=new Dictionary<long,HappinessPeople>();
    private PopulationState? _population;
    private double _elapsed,_nextDay=GameDaySeconds;
    private bool _assigned;
    private int _bucket;
    public void BindPopulation(PopulationState population)
    {RequireBackgroundOwner();if(IsBackgroundWorker)throw new InvalidOperationException("Population binding is main-thread-only");_population=population;}
    private static long Long(D d,string key)=>d.TryGetValue(key,out var v)?v.AsInt64():0;
    private static bool Flag(D d,string key)=>d.TryGetValue(key,out var v)&&v.AsBool();
    private static Vector2[] Polygon(D d)=>d.TryGetValue("polygon",out var v)?v.AsVector2Array():System.Array.Empty<Vector2>();
    public void SetWorld(A buildings,A facilities,double[] roads)
    {
        RequireBackgroundOwner();
        var snapshot=CaptureWorld(buildings,facilities,roads);
        if(_backgroundEnabled&&!IsBackgroundWorker){_backgroundCommands.Add(new WorldCommand(snapshot));return;}
        ApplyWorld(snapshot);
    }
    private void ApplyWorld(WorldSnapshot snapshot)
    {
        var roads=snapshot.Roads.ToArray();
        var previous=new Dictionary<long,Building>(_buildings);var previousFacilities=new Dictionary<long,Facility>(_facilities);
        var pending=_priorWorldSupplies;_priorWorldSupplies=null;
        var previousAnchors=new Dictionary<long,Anchor?>(_facilityAnchors);bool roadsChanged=!_indexedRoads.SequenceEqual(roads);_indexedRoads=(double[])roads.Clone();
        _buildings.Clear();_facilities.Clear();_routes.Clear();
        _buildings.EnsureCapacity(snapshot.Buildings.Length);
        _states.EnsureCapacity(snapshot.Buildings.Length);
        foreach(var bucket in _buckets)bucket.Clear();
        foreach(var value in snapshot.Buildings)
        {
            long id=value.Id;
            var b=new Building {Id=id,Road=value.Road,Position=value.Position,Polygon=value.Polygon.ToArray(),Zone=value.Zone,
                Level=value.Level,Power=value.Power,Water=value.Water,Noise=value.Noise,Fixture=value.Fixture};
            if(previous.TryGetValue(id,out var old))
            {
                var accepted=pending!=null&&pending.TryGetValue(id,out var earlier)?earlier:(old.Power,old.Water);
                if(accepted!=(b.Power,b.Water))(_priorWorldSupplies??=new())[id]=accepted;
            }
            _buildings[id]=b;_buckets[(int)(((id%75)+75)%75)].Add(b);
            if(!_states.TryGetValue(id,out var state))_states[id]=state=new(){Factors=_emptyFactors};
            if(state.Level!=b.Level){state.Since=null;state.Pending=false;}state.Level=b.Level;
        }
        // The rebuilt index already contains the exact set of surviving IDs.
        foreach(long id in _states.Keys.ToArray())if(!_buildings.ContainsKey(id))_states.Remove(id);
        foreach(var value in snapshot.Facilities)
        {
            var f=new Facility {Id=value.Id,Road=value.Road,Position=value.Position,Polygon=value.Polygon.ToArray(),
                Kind=value.Kind,School=value.School,Capacity=value.Capacity};
            if(f.Kind=="fire")f.Capacity*=_fireMultiplier;
            _facilities[f.Id]=f;
        }
        // Derived from the scoring world's metre coordinates, including on checkpoint restore.
        var clocks=_facilities.Values.Where(f=>f.Kind=="clock-square").ToArray();
        int cityBonus=_facilities.Values.Any(f=>f.Kind=="sky-tower")?3:0;
        foreach(var b in _buildings.Values)
            b.LandmarkBonus=cityBonus+(clocks.Any(f=>b.Position.DistanceSquaredTo(f.Position)<=1500*1500)?5:0);
        BuildRoads(roads);IndexSpatial();InvalidateSpatial(previous,previousFacilities,previousAnchors,roadsChanged);RefreshGroups();
    }
    private void RefreshGroups()
    {
        if(IsBackgroundWorker){_groups=_submittedGroups??_buildings.ToDictionary(p=>p.Key,p=>p.Value.Fixture);return;}
        _groups=_population?.HappinessGroups()??_buildings.ToDictionary(p=>p.Key,p=>p.Value.Fixture);
    }
    private HappinessPeople People(long id)=>_groups.TryGetValue(id,out var p)?p:EmptyPeople;
    private void BuildRoads(double[] roads)
    {
        if(roads.Length%5!=0)throw new ArgumentException("Road segments require road ID and endpoint XY pairs");
        _edges.Clear();_graph.Clear();var nodes=new Dictionary<(long,long),int>();
        int Node(Vector2 position)
        {
            var key=((long)Math.Round(position.X*1000),(long)Math.Round(position.Y*1000));
            if(!nodes.TryGetValue(key,out int id)){id=nodes.Count;nodes[key]=id;_graph.Add(new());}return id;
        }
        for(int i=0;i<roads.Length;i+=5)
        {
            var a=new Vector2((float)roads[i+1],(float)roads[i+2]);var b=new Vector2((float)roads[i+3],(float)roads[i+4]);
            double length=a.DistanceTo(b);if(length<.00001)continue;int from=Node(a),to=Node(b);
            _edges.Add(new(from,to,(long)roads[i],a,b,length));_graph[from].Add((to,length));_graph[to].Add((from,length));
        }
    }
    private Anchor? Attach(long road,Vector2 point)
    {
        if(road<0)return null;double nearest=double.PositiveInfinity;Anchor? anchor=null;
        for(int i=0;i<_edges.Count;i++)
        {
            var edge=_edges[i];if(edge.Road!=road)continue;Vector2 delta=edge.End-edge.Start;
            double t=Math.Clamp((point-edge.Start).Dot(delta)/delta.LengthSquared(),0,1);Vector2 projected=edge.Start+delta*(float)t;
            double gap=point.DistanceSquaredTo(projected);if(gap<nearest){nearest=gap;anchor=new(i,t*edge.Length);}
        }
        return anchor;
    }
    private double Distance(Building building,Facility facility)
    {
        var target=_buildingAnchors.GetValueOrDefault(building.Id);if(target==null)return double.PositiveInfinity;
        if(!_routes.TryGetValue(facility.Id,out var route))
        {
            var start=_facilityAnchors.GetValueOrDefault(facility.Id);if(start==null)return double.PositiveInfinity;
            var costs=Enumerable.Repeat(double.PositiveInfinity,_graph.Count).ToArray();var queue=new PriorityQueue<int,double>();
            var e=_edges[start.Value.Edge];costs[e.A]=start.Value.FromStart;costs[e.B]=e.Length-start.Value.FromStart;
            queue.Enqueue(e.A,costs[e.A]);queue.Enqueue(e.B,costs[e.B]);
            while(queue.TryDequeue(out int node,out double cost))
            {
                if(cost>costs[node])continue;
                foreach(var next in _graph[node])if(cost+next.Cost<costs[next.Node]){costs[next.Node]=cost+next.Cost;queue.Enqueue(next.Node,costs[next.Node]);}
            }
            _routes[facility.Id]=route=(start.Value,costs);
        }
        var edge=_edges[target.Value.Edge];double result=Math.Min(route.Costs[edge.A]+target.Value.FromStart,route.Costs[edge.B]+edge.Length-target.Value.FromStart);
        if(target.Value.Edge==route.Anchor.Edge)result=Math.Min(result,Math.Abs(target.Value.FromStart-route.Anchor.FromStart));
        return result;
    }
    public int DistanceScore(double metres)=>!double.IsFinite(metres)||metres>6000.00001?0:Math.Max(5,11-Math.Max(1,(int)Math.Ceiling((metres-.00001)/1000)));
    private int Demand(Building b,string kind,int school)=>kind=="fire"?1:kind=="education"?People(b.Id).Students[school]:People(b.Id).Count;
    private void AssignServices(bool educationOnly=false)
    {
        if(educationOnly)
        {
            foreach(var key in _assignments.Keys.Where(k=>k.Kind=="education").ToArray())_assignments.Remove(key);
        }
        else _assignments.Clear();
        _assigned=true;
        foreach(string kind in educationOnly?new[]{"education"}:new[]{"health","police","fire","education"})
        for(int school=0;school<(kind=="education"?4:1);school++)
        {
            double scale=kind=="education"?_cards.SchoolCapacity:1;
            var remaining=_facilities.Values.Where(f=>f.Kind==kind&&(kind!="education"||f.School==school)).ToDictionary(f=>f.Id,f=>f.Capacity*scale);
            var pairs=new List<(double Distance,long Building,long Facility)>();
            foreach(var f in _facilities.Values.Where(f=>remaining.ContainsKey(f.Id)))foreach(var b in ServiceCandidates(f))
            {
                if(Demand(b,kind,school)<=0)continue;double distance=Distance(b,f);if(DistanceScore(distance)>0)pairs.Add((distance,b.Id,f.Id));
            }
            pairs.Sort((a,b)=>{int order=a.Distance.CompareTo(b.Distance);if(order!=0)return order;order=a.Building.CompareTo(b.Building);return order!=0?order:a.Facility.CompareTo(b.Facility);});
            foreach(var pair in pairs)
            {
                var key=(pair.Building,kind,school);int demand=Demand(_buildings[pair.Building],kind,school);
                if(_assignments.ContainsKey(key)||remaining[pair.Facility]<demand)continue;
                remaining[pair.Facility]-=demand;_assignments[key]=pair.Facility;
            }
        }
    }
    private double Service(Building b,string kind,int school=0)=>_assignments.TryGetValue((b.Id,kind,school),out long id)&&_facilities.TryGetValue(id,out var f)?DistanceScore(Distance(b,f)):0;
    private static bool OnSegment(Vector2 p,Vector2 a,Vector2 b)=>Math.Abs((b-a).Cross(p-a))<.00001&&(p-a).Dot(p-b)<=.00001;
    private static bool Inside(Vector2 p,Vector2[] polygon)
    {
        bool inside=false;
        for(int i=0,j=polygon.Length-1;i<polygon.Length;j=i++)
        {
            var a=polygon[j];var b=polygon[i];if(OnSegment(p,a,b))return true;
            if((a.Y>p.Y)!=(b.Y>p.Y)&&p.X<(b.X-a.X)*(p.Y-a.Y)/(b.Y-a.Y)+a.X)inside=!inside;
        }
        return inside;
    }
    private static bool Crosses(Vector2 from,Vector2 to,Vector2[] polygon)
    {
        if(Inside(from,polygon)||Inside(to,polygon))return true;
        for(int i=0;i<polygon.Length;i++)
        {
            var a=polygon[i];var b=polygon[(i+1)%polygon.Length];var r=to-from;var s=b-a;double cross=r.Cross(s);
            if(Math.Abs(cross)<.000001){if(OnSegment(a,from,to)||OnSegment(b,from,to))return true;continue;}
            double t=(a-from).Cross(s)/cross,u=(a-from).Cross(r)/cross;if(t>=0&&t<=1&&u>=0&&u<=1)return true;
        }
        return false;
    }
    private double Pollution(Building b)
    {
        double penalty=b.Noise?5:0;
        double Source(Vector2 position,bool heavy)
        {
            double distance=b.Position.DistanceTo(position);double value=heavy?(distance<=300?15:distance<=600?8:0):(distance<=100?10:distance<=200?5:0);
            if(value>0&&b.Zone=="residential"&&Buffered(position,b.Position))value*=.5;
            return value;
        }
        foreach(var source in _industrialGrid.Near(b.Position,200.001)){penalty+=Source(source.Position,false);if(penalty>=15)return -15;}
        foreach(var source in _pollutionGrid.Near(b.Position,600.001)){penalty+=Source(source.Position,true);if(penalty>=15)return -15;}
        return -Math.Min(15,penalty);
    }
    private ScoreInputs InputsFor(Building b,double pollution,bool park)
    {
        var people=People(b.Id);double education=0;int students=0;
        for(int i=0;i<people.Students.Count;i++)students=checked(students+people.Students[i]);
        if(students>0)for(int i=0;i<4;i++)education+=Service(b,"education",i)*people.Students[i]/students;
        var finance=_population?.FinanceFactors(b.Id)??(_goods,_tax);
        return new ScoreInputs(people.Eligible>0?(double)people.Employed/people.Eligible:0,
            Service(b,"health"),Service(b,"police"),Service(b,"fire"),education,
            park?5:0,_states[b.Id].Housing,pollution,b.LandmarkBonus,finance.Item1,finance.Item2,_incidentLoss.GetValueOrDefault(b.Id),_fullGarbage.Contains(b.Id));
    }
    // The waste ledger can arrive before SetWorld or a building's first bucket.
    private HashSet<long> _fullGarbage=new();
    public long[] ApplyGarbage(long[] fullIds,bool restoring)
    {
        RequireBackgroundOwner();
        if(_backgroundEnabled)throw new InvalidOperationException("Waste edits require synchronous or full-city worker ownership");
        var previous=_fullGarbage;
        _fullGarbage=new(fullIds);
        if(restoring)return Array.Empty<long>();
        previous.SymmetricExceptWith(_fullGarbage);
        var changed=new List<long>();
        foreach(long id in previous)
        {
            if(!_states.TryGetValue(id,out var s)||!s.Initialized)continue;
            ApplyLocalLoss(_buildings[id],s,0);
            changed.Add(id);
        }
        if(changed.Count>0)UpdateCityHappiness();
        return changed.ToArray();
    }
    // Apply the incident shock to the score before garbage so collection can
    // never undo incident damage, even when the combined losses reach zero.
    private void ApplyLocalLoss(Building b,State s,double shock)
    {
        double clean=Math.Max(0,(s.Outage?.SavedActual??s.Actual)+s.GarbageCredit+shock);
        s.GarbageCredit=_fullGarbage.Contains(b.Id)?Math.Min(clean,_garbage):0;
        s.Actual=Math.Min(100,clean-s.GarbageCredit);
        if(s.Outage is { } outage)
        {
            s.Outage=new(outage.Started,s.Actual);
            s.Actual=s.Outage.Value.ActualAt(_elapsed);
        }
        Target(b,s);
        ObserveGrowth(b,s);
    }
    // Derived from the incident ledger. Restoring a save must not repeat the initial shock.
    private readonly Dictionary<long,double> _incidentLoss=new();
    public long[] ApplyIncidentLoss(D losses,bool restoring)
    {
        RequireBackgroundOwner();
        var changed=new List<long>();
        var affected=new HashSet<long>(_incidentLoss.Keys);
        foreach(var key in losses.Keys)affected.Add(key.AsInt64());
        foreach(long id in affected)
        {
            double prior=_incidentLoss.GetValueOrDefault(id);
            double next=losses.TryGetValue(id,out var loss)?loss.AsDouble():0;
            if(next==prior)continue;
            if(next==0)_incidentLoss.Remove(id);else _incidentLoss[id]=next;
            if(restoring||!_states.TryGetValue(id,out var s)||!s.Initialized)continue;
            ApplyLocalLoss(_buildings[id],s,Math.Min(0,next-prior));
            changed.Add(id);
        }
        if(changed.Count>0)UpdateCityHappiness();
        return changed.ToArray();
    }
    public D ServiceFactors(long id)
    {
        RequireBackgroundOwner();
        // A newly restored city can roll before the first happiness world sync.
        return _buildings.TryGetValue(id,out var building)?Calculate(building).Factors.Duplicate(true):new D();
    }
    private BuildingScore Calculate(Building b)=>new(CachedScore(b,InputsFor(b,CachedPollution(b),CachedPark(b))),b.Power&&b.Water);
    public D Preview(long id)
    {
        RequireBackgroundOwner();
        if(_backgroundEnabled&&!IsBackgroundWorker)return PublishedPreview(id);
        var score=Calculate(_buildings[id]);
        return WithOutage(new D {["target"]=score.Target,["factors"]=score.Factors.Duplicate(true)},_states[id].Outage);
    }
    private void Target(Building b,State state)=>SetTarget(state,Calculate(b));
    // Both owners treat the factor snapshot as read-only. Inspect, Preview and
    // checkpoints still copy it; the worker publishes a separate immutable map.
    private static void SetTarget(State state,BuildingScore score){state.Target=score.Target;state.Factors=score.Factors;}
    private bool Qualifies(Building b,State s)
    {
        if(!s.Initialized||!b.Power||!b.Water||People(b.Id).Count<=0||b.Level>=5)return false;
        double baseline=40+b.Level*10+_growthThresholdDelta;
        return s.Actual>=(_population?.TaxGrowthThreshold(b.Zone,b.Level+1,baseline)??baseline);
    }
    private bool ObserveOutage(Building b,State s)
    {
        if(!b.Power||!b.Water)
        {
            if(s.Outage is { } active){s.Actual=active.ActualAt(_elapsed);return false;}
            s.Outage=new(_elapsed,s.Actual);
            s.OutageRecovery=false;
        }
        else
        {
            if(s.Outage is not { } active)return false;
            bool late=_elapsed-active.Started>GameDaySeconds;
            s.Actual=late?active.ActualAt(_elapsed):active.SavedActual;
            if(late&&s.GarbageCredit>0)
            {
                var clean=active with {SavedActual=active.SavedActual+s.GarbageCredit};
                s.GarbageCredit=clean.ActualAt(_elapsed)-s.Actual;
            }
            s.OutageRecovery=late&&s.Actual<active.SavedActual&&PopulationState.IsLowHousing(b.Level,s.Actual);
            s.Outage=null;
        }
        if(s.Initialized)Target(b,s);
        return true;
    }
    private void ObserveGrowth(Building b,State s)
    {
        if(!s.Since.HasValue||Qualifies(b,s))return;
        s.Since=null;
        if(IsBackgroundWorker)_backgroundDirtyStates.Add(b.Id);
    }
    // Reuse String Variants across a tick's rows without changing public key types
    // or sharing mutable dictionaries. The engine copies keys and retains values on insert.
    private sealed class InspectKeys:IDisposable
    {
        internal readonly Variant Initialized="initialized", Actual="actual", Target="target", Factors="factors",
            Housing="housing", Held="held_seconds", OutageSince="outage_since", OutageActual="pre_outage_actual";
        public void Dispose()
        {
            Initialized.Dispose();Actual.Dispose();Target.Dispose();Factors.Dispose();
            Housing.Dispose();Held.Dispose();OutageSince.Dispose();OutageActual.Dispose();
        }
    }
    private D InspectState(State s,InspectKeys keys)
    {
        using var factors=s.Factors.Duplicate(true);
        using Variant value=factors;
        var row=new D {[keys.Initialized]=s.Initialized,[keys.Actual]=s.Actual,[keys.Target]=s.Target,[keys.Factors]=value,
            [keys.Housing]=s.Housing,[keys.Held]=s.Since.HasValue?Math.Max(0,_elapsed-s.Since.Value):0};
        if(s.Outage is { } active){row[keys.OutageSince]=active.Started;row[keys.OutageActual]=active.SavedActual;}
        return row;
    }
    private void WriteUpdate(D updates,long id,State s,InspectKeys keys)
    {
        using var row=InspectState(s,keys);
        using Variant value=row;
        updates[id]=value;
    }
    public D Inspect(long id)
    {
        RequireBackgroundOwner();
        if(_backgroundEnabled&&!IsBackgroundWorker)return PublishedInspect(id);
        using var keys=new InspectKeys();
        return InspectState(_states[id],keys);
    }
    private Variant _cityHappiness;
    public Variant CityHappiness()
    {RequireBackgroundOwner();return _backgroundEnabled&&!IsBackgroundWorker?_publishedBackground.CityHappiness:_cityHappiness;}
    private void UpdateCityHappiness()
    {
        double weighted=0;int residents=0;bool complete=true;
        foreach(var b in _buildings.Values)
        {
            if(b.Zone!="residential")continue;int count=People(b.Id).Count;if(count<=0)continue;
            residents+=count;var state=_states[b.Id];complete&=state.Initialized;weighted+=state.Actual*count;
        }
        _cityHappiness=residents>0&&complete?Variant.From(weighted/residents):default;
    }
    public D Tick(double seconds,long[] supplies)=>TickCore(seconds,supplies,false);
    // The detached adapter reads outage episodes from the immutable city view.
    // Its compatibility rows only consume initialized scores, unlike public Tick.
    public D TickCityRows(double seconds,long[] supplies)=>TickCore(seconds,supplies,true);
    private D TickCore(double seconds,long[] supplies,bool initializedRowsOnly)
    {
        RequireBackgroundOwner();
        if(_backgroundEnabled&&!IsBackgroundWorker)throw new InvalidOperationException("Use SubmitBackgroundTick/PublishBackgroundTick while background mode is enabled");
        using var upgrades=new A();using var updates=new D();
        using Variant upgradeRows=upgrades,updateRows=updates;
        if(!double.IsFinite(seconds)||seconds<=0)return new D {["upgrades"]=upgradeRows,["updates"]=updateRows};
        using var keys=new InspectKeys();
        _restoreCardEffects=false;
        _elapsed+=seconds;RefreshGroups();
        // Supply snapshots are observations at the accepted tick's endpoint. Earlier
        // housing decisions see the previous supply and the decay at their boundary.
        if(_nextDay<_elapsed-1e-8)AdvanceBeforeSupplyObservation(updates,keys);
        _priorWorldSupplies=null;
        for(int i=0;i+2<supplies.Length;i+=3)if(_buildings.TryGetValue(supplies[i],out var b)){b.Power=supplies[i+1]!=0;b.Water=supplies[i+2]!=0;}
        if(!_assigned)AssignServices();
        bool atDay=_elapsed+1e-8>=_nextDay;
        HashSet<long>? repairedAtDay=null;
        foreach(var b in _buildings.Values)
        {
            var s=_states[b.Id];
            if(!b.Power||!b.Water||s.Outage.HasValue)
            {
                double before=s.Actual;bool transition=ObserveOutage(b,s);
                ObserveGrowth(b,s);
                if((transition||before!=s.Actual)&&(!initializedRowsOnly||s.Initialized))WriteUpdate(updates,b.Id,s,keys);
                if(atDay&&transition&&s.Outage==null)(repairedAtDay??=new()).Add(b.Id);
            }
            else ObserveGrowth(b,s);
            // Since is the persisted origin of earned growth time. Credit only
            // this eligible interval, not the hold earned before the card edit.
            if(_businessGrowthRate!=1 && s.Since.HasValue && !s.Pending && b.Zone is "commercial" or "industrial")
                s.Since-=seconds*(_businessGrowthRate-1);
        }
        if(atDay)AdvanceHappinessDay(updates,repairedAtDay,keys);
        var prepared=PrepareBucket(_buckets[_bucket]);int preparedIndex=0;
        foreach(var b in _buckets[_bucket])
        {
            var s=_states[b.Id];if(prepared==null)Target(b,s);else PublishTarget(b,s,prepared[preparedIndex++]);
            if(!s.Initialized){AdvanceActual(b,s,true);s.Initialized=true;}
            ObserveGrowth(b,s);if(!s.Since.HasValue&&Qualifies(b,s))s.Since=_elapsed;
            if(s.Since.HasValue&&_elapsed-s.Since.Value>=GameDaySeconds-1e-8&&!s.Pending){s.Pending=true;upgrades.Add(b.Id);}
            WriteUpdate(updates,b.Id,s,keys);
        }
        _bucket=(_bucket+1)%75;UpdateCityHappiness();return new D {["upgrades"]=upgradeRows,["updates"]=updateRows,["city_happiness"]=_cityHappiness};
    }
    private void AdvanceActual(Building b,State s,bool initial)
    {
        // Smooth before flooring: a day of incident recovery cannot both add
        // five visible points and replenish a clipped pickup credit.
        double loss=b.Power&&b.Water&&_fullGarbage.Contains(b.Id)?_garbage:0;
        double target=s.Target;
        if(loss>0&&target==0)
        {
            foreach(var value in s.Factors.Values)target+=value.AsDouble();
            target=Math.Max(-loss,target);
        }
        double prior=s.Actual>0?s.Actual:s.GarbageCredit-loss;
        double next=initial?target:prior+Math.Clamp(target-prior,-5,5);
        s.Actual=Math.Max(0,next);
        s.GarbageCredit=Math.Max(0,loss+Math.Min(0,next));
    }
    private void AdvanceHappinessDay(D updates,HashSet<long>? repairedAtBoundary,InspectKeys keys)
    {
        AssignServices();
        foreach(var b in _buildings.Values)
        {
            var s=_states[b.Id];if(!s.Initialized)continue;
            int neighbors=b.Zone=="residential"?HigherNeighbors(b):0;
            s.Housing+=Math.Sign(Math.Min(5,neighbors)-s.Housing);Target(b,s);
            if(s.Outage is { } active)s.Actual=active.ActualAt(_nextDay);
            else if(b.Power&&b.Water&&(repairedAtBoundary==null||!repairedAtBoundary.Contains(b.Id)))AdvanceActual(b,s,false);
            if(s.OutageRecovery&&!PopulationState.IsLowHousing(b.Level,s.Actual))s.OutageRecovery=false;
            ObserveGrowth(b,s);WriteUpdate(updates,b.Id,s,keys);
        }
        if(_population!=null)
        {
            var housing=new Dictionary<long,PopulationState.HousingCondition>();
            HashSet<long>? recoveringHomes=null;
            foreach(var b in _buildings.Values)
            {
                var s=_states[b.Id];Target(b,s);
                double infrastructure=_population.FringeInfrastructure(b.Id,Service(b,"health"),Service(b,"police"),Service(b,"fire"),Service(b,"education"),CachedPark(b),b.Power,b.Water,b.Road>=0);
                bool outage=s.Outage.HasValue;
                bool exitReady=s.Outage is { } active&&PopulationState.OutageExitReady((_nextDay-active.Started)/GameDaySeconds);
                housing[b.Id]=new(b.Level,s.Actual,s.Target,infrastructure,outage,exitReady);
                if(s.OutageRecovery)(recoveringHomes??=new()).Add(b.Id);
            }
            _population.ApplyHousingHappiness((long)Math.Floor(_nextDay/GameDaySeconds),housing,recoveringHomes);RefreshGroups();
        }
        _nextDay+=GameDaySeconds;
    }
    private void AdvanceBeforeSupplyObservation(D updates,InspectKeys keys)
    {
        List<(Building Building,bool Power,bool Water)>? endpoint=null;
        if(_priorWorldSupplies!=null)
        {
            endpoint=new(_priorWorldSupplies.Count);
            foreach(var (id,accepted) in _priorWorldSupplies)
            {
                var b=_buildings[id];endpoint.Add((b,b.Power,b.Water));
                (b.Power,b.Water)=accepted;
            }
        }
        try {while(_nextDay<_elapsed-1e-8)AdvanceHappinessDay(updates,null,keys);}
        finally
        {
            if(endpoint!=null)foreach(var row in endpoint)(row.Building.Power,row.Building.Water)=(row.Power,row.Water);
        }
    }
    public void Acknowledge(long id,bool success,int level)
    {
        RequireBackgroundOwner();
        if(_backgroundEnabled&&!IsBackgroundWorker){_backgroundCommands.Add(new AcknowledgeCommand(id,success,level));return;}
        if(!_states.TryGetValue(id,out var s)||!_buildings.TryGetValue(id,out var b))return;
        s.Pending=false;if(success){b.Level=level;s.Level=level;s.Since=Qualifies(b,s)?_elapsed:null;}
    }
}
