using Godot;
using System;
using System.Collections.Generic;
using D = Godot.Collections.Dictionary;

// GDScript cannot catch exceptions thrown by the managed checkpoint importers.
// Probe on disposable, synchronous cores before boot can publish a partial city.
public partial class SaveCheckpointGuard : RefCounted
{
    public bool CanImport(D population, D config, D happiness)
    {
        try
        {
            using var people = new PopulationCore();
            people.Configure(config);
            people.ImportState(population["people"].AsGodotArray(), population["households"].AsGodotArray(),
                population.TryGetValue("workplaces", out var works) ? works.AsGodotDictionary() : new D());
            if (population.TryGetValue("labor_policy", out var labor))
                people.ImportLaborPolicyState(labor.AsGodotDictionary());
            if (population.TryGetValue("tax_policy", out var tax))
                people.ImportTaxCheckpoint(tax.AsGodotDictionary());
            if (population.TryGetValue("immigration_fifths", out var fifths))
                people.RestoreImmigrationFifths(checked((int)fifths.AsInt64()));
            using var scores = new HappinessCore();
            scores.ImportCityCheckpoint(happiness);
            return true;
        }
        catch (Exception error) when (error is ArgumentException or InvalidCastException or
            KeyNotFoundException or IndexOutOfRangeException or ArithmeticException or
            InvalidOperationException or FormatException)
        {
            return false;
        }
    }
}
