using System;
using System.Collections.Generic;
using System.IO;
using System.Windows;
using System.Windows.Media;
using System.Windows.Threading;
using Tomato;

namespace Tomato.Tests
{
    // Exercises the real animation window even on CI desktops with system animation
    // disabled. Does not change that user's system preference or startup registration.
    internal static class HangingRenderVerification
    {
        static void Ignore()
        {
        }

        public static int Run()
        {
            var app = new Application
            {
                ShutdownMode = ShutdownMode.OnExplicitShutdown
            };
            var c = new AppController(app, Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "render-smoke-state.xml"), new StartupVerification.FakeRegistration());
            var lines = new List<string>();
            var frames = new List<double>();
            HangingWindow window = null;
            int cycle = 0, exitCode = 0, collections = 0;
            double began = 0, firstFrame = 0;
            var timer = new DispatcherTimer
            {
                Interval = TimeSpan.FromMilliseconds(40)
            };
            EventHandler sample = delegate (object sender, EventArgs args)
            {
                if (window == null || !window.Motion.Animating)
                    return;
                double stamp = ((RenderingEventArgs)args).RenderingTime.TotalMilliseconds;
                if (frames.Count == 0)
                    firstFrame = (HangingWindow.Now - began) * 1000;
                if (frames.Count == 0 || frames[frames.Count - 1] != stamp)
                    frames.Add(stamp);
            };
            Action finish = delegate
            {
                timer.Stop();
                CompositionTarget.Rendering -= sample;
                if (window != null)
                    window.CloseForOwner();
                window = null;
                File.WriteAllLines(Path.Combine(AppDomain.CurrentDomain.BaseDirectory, "hanging-render-smoke-results.txt"), lines);
                app.Shutdown();
            };
            try
            {
                c.Launch(false, false);
                var art = Art.TomatoImage(880);
                var editorArt = c.Window.IdleSnapshot();
                c.StopWheelFeedback();
                c.Window.Hide();
                Rect area = SystemParameters.WorkArea;
                Rect editor = new Rect(area.Left + 40, area.Top + Math.Min(200, area.Height - 260), 220, 220);
                Rect home = new Rect(area.Right - 110, area.Top + 32, 60, 60);
                lines.Add("Native animation: " + area.Width + " x " + area.Height + " DIP; render tier=" + (RenderCapability.Tier >> 16) + "; OS animations=" + SystemParameters.ClientAreaAnimation);
                timer.Tick += delegate
                {
                    try
                    {
                        if (window != null && window.Motion.Animating)
                        {
                            if (HangingWindow.Now - began > 15)
                                throw new Exception("Return did not settle within 15 seconds");
                            return;
                        }

                        if (window != null)
                        {
                            if (window.Motion.Phase != HangingPhase.Hanging || window.Motion.Fruit != home || frames.Count < 10)
                                throw new Exception("Native return must produce frames and settle exactly");
                            var intervals = new List<double>();
                            int longFrames = 0;
                            for (int i = 1; i < frames.Count; i++)
                            {
                                double dt = frames[i] - frames[i - 1];
                                intervals.Add(dt);
                                if (dt > 50)
                                    longFrames++;
                            }

                            intervals.Sort();
                            lines.Add("PASS cycle=" + cycle + "; frames=" + frames.Count + "; first-frame=" + firstFrame.ToString("F2") + " ms; average=" + ((frames[frames.Count - 1] - frames[0]) / (frames.Count - 1)).ToString("F2") + " ms; p95=" + intervals[(int)Math.Ceiling(intervals.Count * .95) - 1].ToString("F2") + " ms; maximum=" + intervals[intervals.Count - 1].ToString("F2") + " ms; over-50ms=" + longFrames + "; gen0=" + (GC.CollectionCount(0) - collections));
                            // Optional counters keep this same harness compilable against
                            // the unmodified baseline, which predates render diagnostics.
                            var surface = window.Content;
                            var count = surface.GetType().GetProperty("RenderCount");
                            if (count != null)
                            {
                                int renders = (int)count.GetValue(surface, null);
                                double total = (double)surface.GetType().GetProperty("RenderMilliseconds").GetValue(surface, null);
                                double peak = (double)surface.GetType().GetProperty("MaxRenderMilliseconds").GetValue(surface, null);
                                lines.Add("Application drawing CPU: average=" + (total / Math.Max(1, renders)).ToString("F3") + " ms; maximum=" + peak.ToString("F3") + " ms; excludes compositor/display time");
                            }

                            window.CloseForOwner();
                            window = null;
                            CompositionTarget.Rendering -= sample;
                        }

                        if (cycle == 3)
                        {
                            finish();
                            return;
                        }

                        cycle++;
                        frames.Clear();
                        collections = GC.CollectionCount(0);
                        began = HangingWindow.Now;
                        var motion = new HangingMotion(home, new Point(TomatoAttachment.At(home).X, area.Top - 4), area);
                        motion.Return(editor, HangingWindow.Now);
                        window = new HangingWindow(motion, art, editorArt, Ignore, Ignore, Ignore);
                        window.SetBounds(new Rect(area.Left, area.Top - 22, area.Width, area.Height + 44));
                        window.Show();
                        window.Animate();
                        CompositionTarget.Rendering += sample;
                    }
                    catch (Exception ex)
                    {
                        exitCode = 1;
                        lines.Add("FAIL " + ex);
                        finish();
                    }
                };
                timer.Start();
                app.Run();
                return exitCode;
            }
            finally
            {
                timer.Stop();
                CompositionTarget.Rendering -= sample;
                if (window != null)
                    window.CloseForOwner();
                c.Quit();
            }
        }
    }
}
