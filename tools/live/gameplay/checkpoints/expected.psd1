@{
    SchemaVersion = 5
    FinalOffset = 57
    EligibilityOffsets = @(-4,-3,-2,-1,0)
    Window = 16
    Scope = 'windows-live-in-app-impairment'
    Sources = @(0,1,2,3,4)
    TargetOffsets = @(12,13,14,15,16)
    Legs = @{
        impaired = @{
            # Event ID, copy index, observed release/intake offset.
            Intake = @('1 0 5','3 0 5','1 1 6','0 0 7','0 1 8','4 0 13')
            Surviving = @(0,1,3,4)
            X = @(-90,-80,-80,-70,-60)
            BeginOffset = 16
            CueOffset = 17
        }
        zero = @{
            Intake = @('0 0 0','1 0 1','2 0 2','3 0 3','4 0 4')
            Surviving = @(0,1,2,3,4)
            X = @(-90,-80,-70,-60,-50)
            BeginOffset = 15
            CueOffset = 16
        }
    }
}
