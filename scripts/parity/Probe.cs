using System;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Collections.Generic;
using System.Windows;
using Tomato;

static class Probe
{
    static readonly List<string> Output = new List<string>();
    static void Emit(string key, params double[] values)
    {
        Output.Add(key + "," + string.Join(",", values.Select(x => x.ToString("G12", CultureInfo.InvariantCulture))));
    }
    static void Sample(string key, HangingMotion m)
    {
        Emit(key, (int)m.Phase, m.Fruit.X, m.Fruit.Y, m.Fruit.Width, m.Fruit.Height, m.Angle, m.Branch, m.Editor, m.Yaw, m.Pitch, m.Contact, m.Load, m.Opacity, m.Bud.Presence, m.Bud.Mouth, m.Bud.Merge);
        var projection = new VineProjection(m.Root, m.Stem, m.Fruit.Width, m.Load, m.Angle, m.Yaw, m.Pitch);
        var positions = new[] { 0.0, .25, .78, .9, 1.0 };
        for (int i = 0; i < positions.Length; i++)
        {
            var s = projection.Sample(positions[i]);
            Emit(key + "-vine-" + i, s.Center.X, s.Center.Y, s.Tangent.X, s.Tangent.Y, s.Scale, s.Depth, s.Width);
        }
    }
    static void Main(string[] args)
    {
        foreach (string line in File.ReadAllLines(args[0]).Skip(1).Where(x => x.Length > 0))
        {
            var fields = line.Split(',');
            var n = fields.Skip(1).Select(x => double.Parse(x, CultureInfo.InvariantCulture)).ToArray();
            var editor = new Rect(n[0], n[1], n[2], n[3]);
            var screen = new Rect(n[4], n[5], n[6], n[7]);
            var home = new Rect(screen.Right - 74 - 60 * TomatoAttachment.X, screen.Top + 32, 60, 60);
            var root = new Point(TomatoAttachment.At(home).X, screen.Top - 4);
            var m = new HangingMotion(home, root, screen);
            m.Return(editor, 10);
            Emit(fields[0] + "-duration", m.ReachDuration, m.ReturnDuration);
            Rect bounds = m.ReturnBounds;
            Emit(fields[0] + "-bounds", bounds.X, bounds.Y, bounds.Width, bounds.Height);
            var fractions = new[] { 0.0, .01, .1, .25, .5, .75, .9, 1.0 };
            for (int i = 0; i < fractions.Length; i++)
            {
                m.Advance(10 + m.ReturnDuration * fractions[i]);
                Sample(fields[0] + "-return-" + i, m);
            }
            // Fresh models keep each timeline monotonic after the coarse return
            // completes; sample the exact mouth/merge boundaries explicitly.
            var bite = new HangingMotion(home, root, screen);
            bite.Return(editor, 300);
            double arrival = bite.ReachDuration - BranchReturn.CatchSeconds;
            var biteTimes = new[] { arrival, arrival + .22, arrival + .50, bite.ReachDuration };
            for (int i = 0; i < biteTimes.Length; i++)
            {
                bite.Advance(300 + biteTimes[i]);
                Sample(fields[0] + "-bite-" + i, bite);
            }
            // Geometry/window preparation is not animation time.
            var delayed = new HangingMotion(home, root, screen);
            delayed.Return(editor, 500);
            delayed.StartReturnClock(520);
            var firstFrameTimes = new[] { 0.0, .22, delayed.ReachDuration, delayed.ReturnDuration };
            for (int i = 0; i < firstFrameTimes.Length; i++)
            {
                delayed.Advance(520 + firstFrameTimes[i]);
                Sample(fields[0] + "-first-frame-" + i, delayed);
            }
            m.Grab(100);
            Emit(fields[0] + "-threshold", m.Pull(20, 95.999) ? 1 : 0, m.Pull(20, 96) ? 1 : 0);
            m.Release(100);
            m.Advance(100.36); Sample(fields[0] + "-rebound", m);
            m.Advance(100.72); Sample(fields[0] + "-rest", m);
            m.Return(editor, 200);
            m.Advance(200 + m.ReachDuration + .2);
            m.Detach(editor, 210);
            m.Advance(210.34); Sample(fields[0] + "-interrupt", m);
            m.Advance(210.68); Sample(fields[0] + "-complete", m);
        }
        var idle = new IdleDeadline(); idle.Touch(10);
        Emit("idle", idle.Due(69.99, true) ? 1 : 0, idle.Due(70, true) ? 1 : 0, idle.Due(71, false) ? 1 : 0, idle.Due(130.99, true) ? 1 : 0, idle.Due(131, true) ? 1 : 0);
        Directory.CreateDirectory(Path.GetDirectoryName(Path.GetFullPath(args[1])));
        File.WriteAllLines(args[1], Output);
        Console.WriteLine("Exported " + Output.Count + " native C# parity samples");
    }
}
