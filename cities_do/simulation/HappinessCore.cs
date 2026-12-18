using System;
using Godot;
using D=Godot.Collections.Dictionary;

[GlobalClass]
public partial class HappinessCore:RefCounted
{
    private double _goods=10,_commute,_garbage,_tax;
    private int _fireMultiplier=100;
    private readonly record struct CardEffects(double Happiness,double Health,double Pollution,double SchoolCapacity);
    private CardEffects _cards=new(0,0,1,1);
    private double _growthThresholdDelta;
    private double _businessGrowthRate=1;
    private bool _restoreCardEffects;
    public void ApplyCityCards(D modifiers)
    {
        RequireBackgroundOwner();
        if(_backgroundEnabled)throw new InvalidOperationException("Card edits require synchronous or full-city worker ownership");
        var next=new CardEffects(Number(modifiers,"happiness"),Number(modifiers,"health"),
            modifiers.TryGetValue("pollution",out var pollution)?pollution.AsDouble():1,
            modifiers.TryGetValue("school_capacity",out var schools)?schools.AsDouble():1);
        // Boot rebinds the same cards after import. Keep the checkpoint's exact
        // bucket targets and service assignments until their scheduled updates.
        bool restoring=_restoreCardEffects;
        _restoreCardEffects=false;
        double threshold=Number(modifiers,"growth_threshold");
        _businessGrowthRate=modifiers.TryGetValue("business_growth",out var growth)?growth.AsDouble():1;
        if(threshold!=_growthThresholdDelta)
        {
            _growthThresholdDelta=threshold;
            if(!restoring)RecheckGrowthThreshold();
        }
        if(next==_cards)return;
        bool reassign=next.SchoolCapacity!=_cards.SchoolCapacity;
        _cards=next;
        // Geometry still supplies raw noise and park data. Only the scored
        // snapshots are policy-dependent, including the serial intern table.
        _scores.Clear();
        foreach(var cached in _targetCache.Values)cached.Inputs=null;
        if(restoring)return;
        RefreshGroups();
        if(reassign&&_assigned)AssignServices(educationOnly:true);
        foreach(var b in _buildings.Values)
        {
            var state=_states[b.Id];
            if(state.Initialized)Target(b,state);
        }
    }
    public void Configure(D config)
    {
        RequireBackgroundOwner();
        var snapshot=new ConfigurationSnapshot(config["goods"].AsDouble(),config["commute"].AsDouble(),
            config["garbage"].AsDouble(),config["tax"].AsDouble(),(int)config["fire_buildings_per_incident"].AsInt64());
        if(_backgroundEnabled&&!IsBackgroundWorker)
        {_mainConfiguration=snapshot;_backgroundCommands.Add(new ConfigureCommand(snapshot));return;}
        ApplyConfiguration(snapshot);
    }
    private void ApplyConfiguration(ConfigurationSnapshot config)
    {_goods=config.Goods;_commute=config.Commute;_garbage=config.Garbage;_tax=config.Tax;_fireMultiplier=config.FireMultiplier;_targetCache.Clear();_scores.Clear();}
    private static double Number(D d,string key)=>d.TryGetValue(key,out var v)?v.AsDouble():0;
    public D Score(D input)
    {
        RequireBackgroundOwner();
        var config=_backgroundEnabled&&!IsBackgroundWorker?_mainConfiguration:new ConfigurationSnapshot(_goods,_commute,_garbage,_tax,_fireMultiplier);
        // The city supplies a positive loss. Standalone legacy scorers can still supply a signed override.
        double garbage=Flag(input,"garbage_full")?-config.Garbage:Math.Min(0,config.Garbage);
        var factors=new D {["base"]=20.0,["money"]=-10+30*Math.Clamp(Number(input,"employment"),0,1),
            ["goods"]=input.ContainsKey("goods")?Math.Clamp(Number(input,"goods"),-15,10):config.Goods,["garbage"]=garbage,["tax"]=input.ContainsKey("tax")?Math.Clamp(Number(input,"tax"),-10,0):config.Tax,
            ["electricity"]=0.0,["water"]=0.0};
        factors["health"]=Math.Clamp(Number(input,"health")+_cards.Health,0,10);
        foreach(string key in new[]{"police","fire","education"})factors[key]=Math.Clamp(Number(input,key),0,10);
        factors["park"]=Math.Clamp(Number(input,"park"),0,5);factors["housing"]=Math.Clamp(Number(input,"housing"),0,5);
        factors["pollution_noise"]=Math.Clamp(Number(input,"pollution_noise")*_cards.Pollution,-15,0);
        double landmark=Number(input,"landmark");if(landmark>0)factors["landmark"]=landmark;
        if(_cards.Happiness!=0)factors["policy"]=_cards.Happiness;
        if(Number(input,"incident")<0)factors["incident"]=Number(input,"incident");
        double target=0;foreach(var value in factors.Values)target+=value.AsDouble();
        if(!input["power"].AsBool()||!input["water"].AsBool())target=0;
        return new D {["target"]=Math.Clamp(target,0,100),["factors"]=factors};
    }
}
