@{
    SchemaVersion = 1
    AbiVersion = 2
    WordEncoding = 'le32'
    SignedWordIndices = @(6, 7)
    RecordBytes = 48
    ExchangeCapacityBytes = 64
    SuccessfulReturnBytes = 48
    RequestFields = @('bytes','version','owner','generation','sequence','caps','x_mm','dx','contact','steps','hits','reserved')
    ReplyFields = @('bytes','version','owner','generation','sequence','actions','dx','observed_x_mm','steps','hits','contact_ack','reserved')

    # Frozen Stage 0 positives, independently specified in S0-7 and the v2 contract.
    # V1-V8 apply the eight masks to X=750, dx=-1 and a begin contact.
    FrozenPositives = @(
        @{ Id = 'V1';  Request = @(48,2,7,3,100,0,0,0,0,4,1,0);       Reply = @(48,2,7,3,100,0,0,0,5,1,0,0) }
        @{ Id = 'V2';  Request = @(48,2,7,3,101,1,0,-1,0,4,1,0);      Reply = @(48,2,7,3,101,1,-1,0,5,1,0,0) }
        @{ Id = 'V3';  Request = @(48,2,7,3,102,2,750,0,0,4,1,0);     Reply = @(48,2,7,3,102,2,0,750,5,1,0,0) }
        @{ Id = 'V4';  Request = @(48,2,7,3,103,3,750,-1,0,4,1,0);    Reply = @(48,2,7,3,103,3,-1,750,5,1,0,0) }
        @{ Id = 'V5';  Request = @(48,2,7,3,104,4,0,0,1,4,1,0);       Reply = @(48,2,7,3,104,4,0,0,5,2,1,0) }
        @{ Id = 'V6';  Request = @(48,2,7,3,105,5,0,-1,1,4,1,0);      Reply = @(48,2,7,3,105,5,-1,0,5,2,1,0) }
        @{ Id = 'V7';  Request = @(48,2,7,3,106,6,750,0,1,4,1,0);     Reply = @(48,2,7,3,106,6,0,750,5,2,1,0) }
        @{ Id = 'V8';  Request = @(48,2,7,3,107,7,750,-1,1,4,1,0);    Reply = @(48,2,7,3,107,7,-1,750,5,2,1,0) }
        @{ Id = 'V9';  Request = @(48,2,7,3,11,5,0,-1,1,4,1,0);       Reply = @(48,2,7,3,11,5,-1,0,5,2,1,0) }
        @{ Id = 'V10'; Request = @(48,2,17,3,41,7,-320,-1,1,15,2,0);  Reply = @(48,2,17,3,41,7,-1,-320,16,3,1,0) }
        @{ Id = 'V11'; Request = @(48,2,17,3,42,0,0,0,0,16,3,0);      Reply = @(48,2,17,3,42,0,0,0,17,3,0,0) }
        @{ Id = 'V12'; Request = @(48,2,17,3,43,3,9000,1,0,17,3,0);   Reply = @(48,2,17,3,43,3,1,9000,18,3,0,0) }
        @{ Id = 'V13'; Request = @(48,2,7,3,110,3,-9000,1,0,4,1,0);   Reply = @(48,2,7,3,110,3,1,-9000,5,1,0,0) }
        @{ Id = 'V14'; Request = @(48,2,7,3,111,4,0,0,1,4,4,0);       Reply = @(48,2,7,3,111,4,0,0,5,5,1,0) }
        @{ Id = 'V15'; Request = @(48,2,7,3,112,4,0,0,1,4294967294,4294967294,0)
                       Reply = @(48,2,7,3,112,4,0,0,4294967295,4294967295,1,0) }
        @{ Id = 'V16'; Request = @(48,2,4294967295,4294967295,4294967295,7,9000,1,1,0,0,0)
                       Reply = @(48,2,4294967295,4294967295,4294967295,7,1,9000,1,1,1,0) }
    )

    Lane = @{ StepMm = 10; MinXMm = -9000; MaxXMm = 9000; SensorXMm = 0; SensorHalfWidthMm = 50; BodyHalfWidthMm = 25 }

    # Independent single-step fixtures. The ABI reply reports the pre-step X.
    LaneSteps = @(
        @{ Id = 'left-to-limit';   StartXMm = -8990; EndXMm = -9000
           Request = @(48,2,7,3,201,3,-8990,-1,0,4,1,0); Reply = @(48,2,7,3,201,3,-1,-8990,5,1,0,0) }
        @{ Id = 'left-at-limit';   StartXMm = -9000; EndXMm = -9000
           Request = @(48,2,7,3,202,3,-9000,-1,0,4,1,0); Reply = @(48,2,7,3,202,3,-1,-9000,5,1,0,0) }
        @{ Id = 'right-to-limit';  StartXMm = 8990; EndXMm = 9000
           Request = @(48,2,7,3,203,3,8990,1,0,4,1,0); Reply = @(48,2,7,3,203,3,1,8990,5,1,0,0) }
        @{ Id = 'right-at-limit';  StartXMm = 9000; EndXMm = 9000
           Request = @(48,2,7,3,204,3,9000,1,0,4,1,0); Reply = @(48,2,7,3,204,3,1,9000,5,1,0,0) }
    )

    # Reference positions chosen off the contact boundary. Begin is a pulse,
    # including on a neutral call carrying the entry event, and is zero on hold/exit.
    ContactObservations = @(
        @{ Sample = 'a-baseline';    XMm = -100; Overlapping = $false; Begins = 0; Ends = 0 }
        @{ Sample = 'a-entry';       XMm = -70;  Overlapping = $true;  Begins = 1; Ends = 0 }
        @{ Sample = 'a-held-inside'; XMm = -70;  Overlapping = $true;  Begins = 0; Ends = 0 }
        @{ Sample = 'a-exit';        XMm = 80;   Overlapping = $false; Begins = 0; Ends = 1 }
    )
    NeutralExchanges = @(
        @{ Id = 'a-outside-neutral'; Sample = 'a-baseline'
           Request = @(48,2,7,3,301,7,-100,0,0,0,0,0); Reply = @(48,2,7,3,301,7,0,-100,1,0,0,0) }
        @{ Id = 'a-entry-neutral'; Sample = 'a-entry'
           Request = @(48,2,7,3,302,7,-70,0,1,1,0,0); Reply = @(48,2,7,3,302,7,0,-70,2,1,1,0) }
        @{ Id = 'a-hold-neutral'; Sample = 'a-held-inside'
           Request = @(48,2,7,3,303,7,-70,0,0,2,1,0); Reply = @(48,2,7,3,303,7,0,-70,3,1,0,0) }
        @{ Id = 'a-outside-after-exit-neutral'; Sample = 'a-exit'
           Request = @(48,2,7,3,304,7,80,0,0,3,1,0); Reply = @(48,2,7,3,304,7,0,80,4,1,0,0) }
    )

    # Confirmed ownership transitions. Begin counts and cue delivery live in the QA inventory.
    ControlHandoffs = @(
        @{ Sample = 'a-entry';      PreviousOwner = 'none'; Owner = 'A'; Recipients = @('A:1') }
        @{ Sample = 'b-entry';      PreviousOwner = 'A';    Owner = 'B'; Recipients = @('A:1','B:1') }
        @{ Sample = 'contention-a'; PreviousOwner = 'B';    Owner = 'A'; Recipients = @('A:1','B:1'); MaxCommittedMovements = 1 }
        @{ Sample = 'contention-b'; PreviousOwner = 'A';    Owner = 'B'; Recipients = @('A:1','B:1'); MaxCommittedMovements = 1 }
    )
}
