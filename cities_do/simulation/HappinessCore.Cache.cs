using System;
using System.Collections.Generic;
using System.Linq;
using Godot;
using D=Godot.Collections.Dictionary;

public partial class HappinessCore
{
    private readonly record struct ScoreInputs(double Employment,double Health,double Police,double Fire,double Education,double Park,double Housing,double Pollution,int Landmark,double Goods,double Tax,double Incident,bool GarbageFull);
    // Utility flags gate the target, not its factors. Keep an owned, read-only factor
    // snapshot with the supplied score so that an outage or repair can reuse both.
    private sealed record ScoredFactors(double SuppliedTarget,D Factors)
    {
        // Only the publication owner calls this after parallel preparation joins.
        private System.Collections.Immutable.ImmutableDictionary<string,double>? _frozen;
        internal System.Collections.Immutable.ImmutableDictionary<string,double> Frozen()=>_frozen??=FreezeFactors(Factors);
    }
    private readonly record struct BuildingScore(ScoredFactors Scoring,bool Supplied)
    {
        internal double Target=>Supplied?Scoring.SuppliedTarget:0;
        internal D Factors=>Scoring.Factors;
    }
    private sealed class CachedTarget
    {
        internal double? Pollution;internal bool? Park;internal ScoreInputs? Inputs;internal ScoredFactors? Scoring;
    }
    private readonly Dictionary<long,CachedTarget> _targetCache=new();
    private double[] _indexedRoads=System.Array.Empty<double>();
    private long _targetEvaluations,_pollutionEvaluations;
    // Per-core, bounded, serial-only interning. Distinguish -0.0 from +0.0 in
    // factor values (record equality otherwise merges them). Never publish D.
    private readonly Dictionary<(ScoreInputs,int),ScoredFactors> _scores=new();
    private long _scoreMaterializations;
    public D CacheStats()=>new D {["target_evaluations"]=_targetEvaluations,["pollution_evaluations"]=_pollutionEvaluations,["score_materializations"]=_scoreMaterializations};
    private static int ZeroSigns(ScoreInputs x)
    {
        static int Bit(double v,int bit)=>v==0 && double.IsNegative(v)?bit:0;
        return Bit(x.Pollution,1)|Bit(x.Goods,2)|Bit(x.Tax,4)|Bit(x.Housing,8);
    }
    private CachedTarget Cache(long id)
    {if(!_targetCache.TryGetValue(id,out var value))_targetCache[id]=value=new();return value;}
    private double CachedPollution(Building b)
    {
        var cache=Cache(b.Id);if(!cache.Pollution.HasValue){cache.Pollution=Pollution(b);_pollutionEvaluations++;}return cache.Pollution.Value;
    }
    private bool CachedPark(Building b)
    {var cache=Cache(b.Id);cache.Park??=HasNearbyPark(b);return cache.Park.Value;}
    private ScoredFactors CachedScore(Building b,ScoreInputs inputs)
    {
        var cache=Cache(b.Id);if(cache.Inputs.HasValue&&cache.Inputs.Value==inputs)return cache.Scoring!;
        cache.Inputs=inputs;_targetEvaluations++;
        var key=(inputs,ZeroSigns(inputs));
        if(!_scores.TryGetValue(key,out var score))
        {
            if(_scores.Count>=1024)_scores.Clear();
            _scores.Add(key,score=EvaluateScore(inputs));
        }
        return cache.Scoring=score;
    }
    private ScoredFactors EvaluateScore(ScoreInputs inputs)
    {
        System.Threading.Interlocked.Increment(ref _scoreMaterializations);
        using var input=new D {["employment"]=inputs.Employment,["power"]=true,["water"]=true,
            ["health"]=inputs.Health,["police"]=inputs.Police,["fire"]=inputs.Fire,["education"]=inputs.Education,
            ["goods"]=inputs.Goods,["tax"]=inputs.Tax,["park"]=inputs.Park,["housing"]=inputs.Housing,["pollution_noise"]=inputs.Pollution,["landmark"]=inputs.Landmark,["incident"]=inputs.Incident,
            ["garbage_full"]=inputs.GarbageFull};
        using var score=Score(input);
        return new(score["target"].AsDouble(),score["factors"].AsGodotDictionary());
    }
    private static bool SameSource(Building a,Building b)=>a.Zone==b.Zone&&a.Position==b.Position;
    private static bool SameFacility(Facility a,Facility b)=>a.Kind==b.Kind&&a.Position==b.Position&&a.Road==b.Road&&a.Polygon.SequenceEqual(b.Polygon);
    private void DirtyPollution(IEnumerable<Building> buildings)
    {foreach(var b in buildings)if(_targetCache.TryGetValue(b.Id,out var cache))cache.Pollution=null;}
    private void DirtyPark(IEnumerable<Building> buildings)
    {foreach(var b in buildings)if(_targetCache.TryGetValue(b.Id,out var cache))cache.Park=null;}
    private void InvalidateSpatial(Dictionary<long,Building> previous,Dictionary<long,Facility> facilities,Dictionary<long,Anchor?> anchors,bool roadsChanged)
    {
        foreach(long id in _targetCache.Keys.ToArray())if(!_buildings.ContainsKey(id))_targetCache.Remove(id);
        foreach(var b in _buildings.Values)
            if(!previous.TryGetValue(b.Id,out var old)||old.Position!=b.Position||old.Zone!=b.Zone||old.Road!=b.Road||old.Noise!=b.Noise)_targetCache.Remove(b.Id);
        foreach(var old in previous.Values)
            if(old.Zone=="industrial"&&(!_buildings.TryGetValue(old.Id,out var b)||!SameSource(old,b)))DirtyPollution(_buildingGrid.Near(old.Position,200.001));
        foreach(var b in _buildings.Values)
            if(b.Zone=="industrial"&&(!previous.TryGetValue(b.Id,out var old)||!SameSource(old,b)))DirtyPollution(_buildingGrid.Near(b.Position,200.001));
        // Road topology has non-local effects on reachable parks, unlike Euclidean pollution.
        if(roadsChanged)foreach(var cache in _targetCache.Values)cache.Park=null;
        void ChangedFacility(Facility f,bool old)
        {
            if(f.Kind=="pollution")DirtyPollution(_buildingGrid.Near(f.Position,600.001));
            if(f.Kind!="park")return;
            if(f.Polygon.Length>0)
            {
                Vector2 min=f.Polygon[0],max=min;foreach(var p in f.Polygon){min=min.Min(p);max=max.Max(p);}
                var pad=new Vector2(600.001f,600.001f);DirtyPollution(_buildingGrid.Box(min-pad,max+pad));
            }
            // Old projected anchors use the old graph. On graph changes all park scores were dirtied already.
            if(roadsChanged)return;
            var map=old?anchors:_facilityAnchors;
            if(map.TryGetValue(f.Id,out var anchor)&&anchor.HasValue)DirtyPark(_serviceBuildingGrid.Near(AnchorPoint(anchor.Value),401));
        }
        foreach(var f in facilities.Values)if(!_facilities.TryGetValue(f.Id,out var next)||!SameFacility(f,next))ChangedFacility(f,true);
        foreach(var f in _facilities.Values)if(!facilities.TryGetValue(f.Id,out var old)||!SameFacility(f,old))ChangedFacility(f,false);
    }
}
