using System;
using System.Linq;
using Godot;
using A=Godot.Collections.Array;
using D=Godot.Collections.Dictionary;

public partial class HappinessCore
{
    // Idle checkpoint includes stale scoring world + exact service assignments. Rebuilding
    // from current geometry alone would change the oracle's delayed rebuild semantics.
    public D ExportCityCheckpoint()
    {
        RequireBackgroundMain();
        if(_pendingBackground!=null)throw new InvalidOperationException("Publish happiness before checkpoint capture");
        // A boundary can enqueue upgrade acknowledgements after publishing its job.
        // Drain those typed commands without another tick before changing ownership.
        if(_backgroundCommands.Count!=0)
        {
            _backgroundWorkerContext.Value=true;
            try
            {
                foreach(var command in _backgroundCommands)
                    switch(command)
                    {
                        case ConfigureCommand config:ApplyConfiguration(config.Configuration);break;
                        case WorldCommand world:ApplyWorld(world.World);break;
                        case AcknowledgeCommand ack:Acknowledge(ack.Id,ack.Success,ack.Level);break;
                    }
                _backgroundCommands.Clear();
            }
            finally{_backgroundWorkerContext.Value=false;}
        }
        var buildings=new A();var facilities=new A();var states=new D();var assignments=new A();
        foreach(var b in _buildings.Values)
            buildings.Add(new D {["id"]=b.Id,["road"]=b.Road,["level"]=b.Level,["zone"]=b.Zone,["position"]=b.Position,["polygon"]=b.Polygon,
                ["power"]=b.Power,["water"]=b.Water,["noise"]=b.Noise,["occupants"]=b.Fixture.Count,["eligible"]=b.Fixture.Eligible,["employed"]=b.Fixture.Employed,
                ["students"]=new A(b.Fixture.Students.Select(n=>Variant.From(n)))});
        foreach(var f in _facilities.Values)
            facilities.Add(new D {["id"]=f.Id,["road"]=f.Road,["kind"]=f.Kind,["school_stage"]=f.School,
                ["capacity"]=f.Capacity,["position"]=f.Position,["polygon"]=f.Polygon});
        foreach(var pair in _states)
        {
            var s=pair.Value;var row=WithOutage(new D {["initialized"]=s.Initialized,["pending"]=s.Pending,["level"]=s.Level,["actual"]=s.Actual,["target"]=s.Target,
                ["housing"]=s.Housing,["since"]=s.Since.HasValue?Variant.From(s.Since.Value):default,["factors"]=s.Factors.Duplicate(true)},s.Outage);
            if(s.OutageRecovery)row["outage_recovery"]=true;
            if(s.GarbageCredit>0)row["garbage_credit"]=s.GarbageCredit;
            states[pair.Key]=row;
        }
        foreach(var p in _assignments)assignments.Add(new D {["building"]=p.Key.Building,["kind"]=p.Key.Kind,["school"]=p.Key.School,["facility"]=p.Value});
        var result=new D {["configuration"]=new D {["goods"]=_goods,["commute"]=_commute,["garbage"]=_garbage,["tax"]=_tax,["fire_buildings_per_incident"]=_fireMultiplier},
            ["buildings"]=buildings,["facilities"]=facilities,["roads"]=(double[])_indexedRoads.Clone(),["states"]=states,["assignments"]=assignments,
            ["elapsed"]=_elapsed,["next_day"]=_nextDay,["bucket"]=_bucket,["assigned"]=_assigned,["city_happiness"]=_cityHappiness};
        if(_priorWorldSupplies!=null)
        {
            var prior=new D();foreach(var (id,supply) in _priorWorldSupplies)prior[id]=new A{ supply.Power,supply.Water };
            result["prior_world_supplies"]=prior;
        }
        return result;
    }
    public void ImportCityCheckpoint(D checkpoint)
    {
        if(_backgroundEnabled)throw new InvalidOperationException("Import requires a fresh synchronous core");
        // The city has already loaded the live waste rule. Pre-F4 saves stored
        // a zero placeholder; the waste ledger rebinds membership after import.
        double liveLoss=_garbage;
        Configure(checkpoint["configuration"].AsGodotDictionary());
        if(liveLoss>0)_garbage=liveLoss;
        _fullGarbage.Clear();
        SetWorld(checkpoint["buildings"].AsGodotArray(),checkpoint["facilities"].AsGodotArray(),checkpoint["roads"].AsFloat64Array());
        _priorWorldSupplies=null;
        if(checkpoint.TryGetValue("prior_world_supplies",out var pending))
        {
            var rows=pending.AsGodotDictionary();
            foreach(var id in rows.Keys)
            {
                var flags=rows[id].AsGodotArray();
                if(!_buildings.ContainsKey(id.AsInt64())||flags.Count!=2||flags[0].VariantType!=Variant.Type.Bool||flags[1].VariantType!=Variant.Type.Bool)
                    throw new ArgumentException("Invalid prior utility supply");
                (_priorWorldSupplies??=new())[id.AsInt64()]=(flags[0].AsBool(),flags[1].AsBool());
            }
        }
        // Checkpoint capacities are already scaled; preserve their exact binary values.
        foreach(var item in checkpoint["facilities"].AsGodotArray())
        {var d=item.AsGodotDictionary();_facilities[d["id"].AsInt64()].Capacity=d["capacity"].AsDouble();}
        _states.Clear();var states=checkpoint["states"].AsGodotDictionary();
        foreach(var key in states.Keys)
        {
            var d=states[key].AsGodotDictionary();
            _states[key.AsInt64()]=new State {Initialized=d["initialized"].AsBool(),Pending=d["pending"].AsBool(),Level=(int)d["level"].AsInt64(),
                Actual=d["actual"].AsDouble(),Target=d["target"].AsDouble(),Housing=d["housing"].AsDouble(),
                Since=d["since"].VariantType==Variant.Type.Nil?null:d["since"].AsDouble(),Factors=d["factors"].AsGodotDictionary().Duplicate(true),
                OutageRecovery=Flag(d,"outage_recovery"),
                GarbageCredit=Number(d,"garbage_credit"),
                Outage=d.TryGetValue("outage_since",out var started)&&d.TryGetValue("pre_outage_actual",out var saved)?new(started.AsDouble(),saved.AsDouble()):null};
        }
        _assignments.Clear();foreach(var item in checkpoint["assignments"].AsGodotArray())
        {var d=item.AsGodotDictionary();_assignments[(d["building"].AsInt64(),d["kind"].AsString(),(int)d["school"].AsInt64())]=d["facility"].AsInt64();}
        _elapsed=checkpoint["elapsed"].AsDouble();_nextDay=checkpoint["next_day"].AsDouble();_bucket=(int)checkpoint["bucket"].AsInt64();
        _assigned=checkpoint["assigned"].AsBool();_cityHappiness=checkpoint["city_happiness"];
        _targetCache.Clear();_cityReadSources.Clear();
        _restoreCardEffects=true;
    }
}
