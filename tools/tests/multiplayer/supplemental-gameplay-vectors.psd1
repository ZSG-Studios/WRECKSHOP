# Prospective data for MAIN review. This does not replace the frozen QA9 oracle.
@{
    SchemaVersion = 1
    Scope = 'windows-live-in-app-impairment'
    Action = 'Move(+1)'
    Baseline = @{ Xmm = -100; Ymm = 0; Zmm = 0; Contacts = 0; Owner = 'A' }
    # Relative authority ticks, relative sequence slots, and IDs only.
    Offers = @(
        @{ Id = 'e0'; Source = 0; SequenceOffset = 0; Target = 12 }
        @{ Id = 'e1'; Source = 1; SequenceOffset = 1; Target = 13 }
        @{ Id = 'e2'; Source = 2; SequenceOffset = 2; Target = 14 }
        @{ Id = 'e3'; Source = 3; SequenceOffset = 3; Target = 15 }
        @{ Id = 'e4'; Source = 4; SequenceOffset = 4; Target = 16 }
    )
    Legs = @{
        impaired = @{
            Drop = @('e2')
            # Ordered consumer observations: logical release, original ID, copy.
            Intake = @('5 e1 0','5 e3 0','6 e1 1','7 e0 0','8 e0 1','13 e4 0')
            InputEffects = @('12 e0','13 e1','15 e3','16 e4')
            CoalescedCopies = @('e1 1','e0 1')
            # Offset, start/sample X, committed X, hits, physical begin, committed cue.
            Steps = @('12 -100 -90 0 0 0','13 -90 -80 0 0 0','14 -80 -80 0 0 0',
                '15 -80 -70 0 0 0','16 -70 -60 1 1 0','17 -60 -60 1 0 1')
            CueRequires = 'Eligible accepted contact-bearing ordinary exchange at +17; no new player movement'
        }
        zero = @{
            Drop = @()
            Intake = @('0 e0 0','1 e1 0','2 e2 0','3 e3 0','4 e4 0')
            InputEffects = @('12 e0','13 e1','14 e2','15 e3','16 e4')
            CoalescedCopies = @()
            Steps = @('12 -100 -90 0 0 0','13 -90 -80 0 0 0','14 -80 -70 0 0 0',
                '15 -70 -60 1 1 0','16 -60 -50 1 0 1','17 -50 -50 1 0 0')
            CueRequires = 'Eligible accepted contact-bearing e4 exchange at +16'
        }
    }
}
