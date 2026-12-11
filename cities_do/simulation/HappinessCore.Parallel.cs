using System;
using System.Collections.Generic;
using System.Linq;
using System.Threading.Tasks;

public partial class HappinessCore
{
    private readonly record struct PreparedTarget(ScoreInputs Inputs,double Pollution,bool Park,ScoredFactors Scoring,bool Evaluated,bool PollutionEvaluated);
    private int _parallelWorkers=Math.Max(1,Math.Min(8,Environment.ProcessorCount-1));
    private int _parallelMinimum=128;
    // Zero is the serial oracle. Positive values force the parallel path for regression tests.
    public void SetParallelWorkers(int workers)
    {_parallelWorkers=Math.Clamp(workers,0,Math.Max(1,Environment.ProcessorCount));_parallelMinimum=workers>0?0:128;}
    private PreparedTarget[]? PrepareBucket(List<Building> batch)
    {
        if(_parallelWorkers<=1||batch.Count<_parallelMinimum)return null;
        // Distance's route cache is the only lazy graph mutation. Finish it before fan-out.
        var attached=_buildings.Values.FirstOrDefault(b=>_buildingAnchors.GetValueOrDefault(b.Id).HasValue);
        if(attached!=null)foreach(var f in _facilities.Values)if(f.Kind=="park"||f.Kind=="health"||f.Kind=="police"||f.Kind=="fire"||f.Kind=="education")Distance(attached,f);
        var prepared=new PreparedTarget[batch.Count];
        Parallel.For(0,batch.Count,new ParallelOptions {MaxDegreeOfParallelism=_parallelWorkers},i=>
        {
            var b=batch[i];_targetCache.TryGetValue(b.Id,out var cache);
            double pollution=cache?.Pollution??Pollution(b);bool park=cache?.Park??HasNearbyPark(b);
            var inputs=InputsFor(b,pollution,park);bool evaluate=cache?.Inputs!=inputs;
            // World, state and existing score snapshots are read-only in the worker loop.
            // Publish newly scored snapshots in bucket order after Parallel.For joins.
            var scoring=evaluate?EvaluateScore(inputs):cache!.Scoring!;
            prepared[i]=new(inputs,pollution,park,scoring,evaluate,cache==null||!cache.Pollution.HasValue);
        });
        return prepared;
    }
    private void PublishTarget(Building b,State state,PreparedTarget prepared)
    {
        var cache=Cache(b.Id);cache.Inputs=prepared.Inputs;cache.Pollution=prepared.Pollution;cache.Park=prepared.Park;cache.Scoring=prepared.Scoring;
        if(prepared.Evaluated)_targetEvaluations++;if(prepared.PollutionEvaluated)_pollutionEvaluations++;
        SetTarget(state,new(prepared.Scoring,b.Power&&b.Water));
    }
}
