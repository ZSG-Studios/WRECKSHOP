// Runs one program in a Windows job object, so every process it starts is counted,
// including one that has finished or whose parent has. Used by startup.ps1.
using System;
using System.ComponentModel;
using System.IO;
using System.Linq;
using System.Runtime.InteropServices;

public sealed class ProcessTree : IDisposable
{
    const uint CreateSuspended = 0x4, CreateNoWindow = 0x08000000;
    const int UseStdHandles = 0x100;
    const int AccountingInfo = 1, ProcessIdList = 3, ExtendedLimits = 9;
    const int KillOnJobClose = 0x2000;

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    struct StartupInfo
    {
        public int Size;
        public string Reserved, Desktop, Title;
        public int X, Y, XSize, YSize, XCountChars, YCountChars, FillAttribute, Flags;
        public short ShowWindow, Reserved2Size;
        public IntPtr Reserved2, StdInput, StdOutput, StdError;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct ProcessInfo { public IntPtr Process, Thread; public int ProcessId, ThreadId; }

    [StructLayout(LayoutKind.Sequential)]
    struct Accounting
    {
        public long UserTime, KernelTime, PeriodUserTime, PeriodKernelTime;
        public int PageFaults, TotalProcesses, ActiveProcesses, TerminatedProcesses;
    }

    [DllImport("kernel32", SetLastError = true, CharSet = CharSet.Unicode)]
    static extern bool CreateProcessW(string application, char[] commandLine, IntPtr processAttributes,
        IntPtr threadAttributes, bool inheritHandles, uint flags, IntPtr environment, string directory,
        ref StartupInfo startup, out ProcessInfo info);
    [DllImport("kernel32", SetLastError = true)] static extern IntPtr CreateJobObjectW(IntPtr attributes, IntPtr name);
    [DllImport("kernel32", SetLastError = true)] static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);
    [DllImport("kernel32", SetLastError = true)] static extern bool QueryInformationJobObject(IntPtr job, int kind, IntPtr data, int size, IntPtr returned);
    [DllImport("kernel32", SetLastError = true)] static extern bool SetInformationJobObject(IntPtr job, int kind, byte[] data, int size);
    [DllImport("kernel32", SetLastError = true)] static extern bool TerminateJobObject(IntPtr job, uint code);
    [DllImport("kernel32", SetLastError = true)] static extern bool TerminateProcess(IntPtr process, uint code);
    [DllImport("kernel32", SetLastError = true)] static extern int ResumeThread(IntPtr thread);
    [DllImport("kernel32", SetLastError = true)] static extern int WaitForSingleObject(IntPtr handle, int milliseconds);
    [DllImport("kernel32", SetLastError = true)] static extern bool GetExitCodeProcess(IntPtr process, out int code);
    [DllImport("kernel32")] static extern bool CloseHandle(IntPtr handle);

    IntPtr job, process;
    public int Id { get; private set; }

    /// Output goes to files, so a process that outlives the program cannot block the reader.
    /// The same path twice keeps both streams in one file, in the order they were written.
    public ProcessTree(string[] command, string directory, string outputPath, string errorPath)
    {
        job = Check(CreateJobObjectW(IntPtr.Zero, IntPtr.Zero));
        try
        {
            // Interrupting the tests must not leave anything running either.
            var limits = new byte[144];
            BitConverter.GetBytes(KillOnJobClose).CopyTo(limits, 16);
            Check(SetInformationJobObject(job, ExtendedLimits, limits, limits.Length));
            using var output = Inheritable(outputPath);
            using var error = errorPath == outputPath ? output : Inheritable(errorPath);
            var startup = new StartupInfo
            {
                Size = Marshal.SizeOf<StartupInfo>(),
                Flags = UseStdHandles,
                StdOutput = output.SafeFileHandle.DangerousGetHandle(),
                StdError = error.SafeFileHandle.DangerousGetHandle(),
            };
            var line = (string.Join(" ", command.Select(Quote)) + "\0").ToCharArray();
            // Its console is hidden, and so is that of any process it starts normally.
            Check(CreateProcessW(null, line, IntPtr.Zero, IntPtr.Zero, true,
                CreateSuspended | CreateNoWindow, IntPtr.Zero, directory, ref startup, out var info));
            process = info.Process;
            Id = info.ProcessId;
            try
            {
                // It has run nothing yet, so no child can start outside the job.
                Check(AssignProcessToJobObject(job, process));
                if (ResumeThread(info.Thread) < 0) throw new Win32Exception();
            }
            catch
            {
                TerminateProcess(process, 1);
                throw;
            }
            finally { CloseHandle(info.Thread); }
        }
        catch
        {
            Dispose();
            throw;
        }
    }

    public bool Wait(int milliseconds) => WaitForSingleObject(process, milliseconds) == 0;

    public int ExitCode
    {
        get
        {
            Check(GetExitCodeProcess(process, out var code));
            return code;
        }
    }

    /// Every process the job ever held, with the program and its console host.
    public int Started => Query(AccountingInfo, Marshal.SizeOf<Accounting>(),
        data => Marshal.PtrToStructure<Accounting>(data).TotalProcesses);

    /// IDs of the processes still running.
    public int[] Running => Query(ProcessIdList, 8 + 1024 * IntPtr.Size, data =>
        Enumerable.Range(0, Marshal.ReadInt32(data, 4))
            .Select(index => (int)Marshal.ReadIntPtr(data, 8 + index * IntPtr.Size)).ToArray());

    public void Stop() => Check(TerminateJobObject(job, 1));

    public void Dispose()
    {
        if (process != IntPtr.Zero) CloseHandle(process);
        if (job != IntPtr.Zero) CloseHandle(job);
        process = job = IntPtr.Zero;
    }

    T Query<T>(int kind, int size, Func<IntPtr, T> read)
    {
        var data = Marshal.AllocHGlobal(size);
        try
        {
            Check(QueryInformationJobObject(job, kind, data, size, IntPtr.Zero));
            return read(data);
        }
        finally { Marshal.FreeHGlobal(data); }
    }

    static FileStream Inheritable(string path) =>
        new(path, FileMode.CreateNew, FileAccess.Write, FileShare.ReadWrite | FileShare.Inheritable);

    static string Quote(string argument)
    {
        if (argument.Contains('"') || argument.EndsWith('\\'))
            throw new ArgumentException($"Unsupported argument: {argument}");
        return argument.Length == 0 || argument.Any(char.IsWhiteSpace) ? $"\"{argument}\"" : argument;
    }

    static void Check(bool succeeded) { if (!succeeded) throw new Win32Exception(); }

    static IntPtr Check(IntPtr handle) => handle != IntPtr.Zero ? handle : throw new Win32Exception();
}
