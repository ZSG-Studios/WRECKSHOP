# Verification

[Overview](README.md)

2027-01-01 · B22 recovery 9872E782 signed -1 and drained. Selection 21 F92517B9, verdict EDDDA5CA, Cargo stdout 3B626729 and stderr C8E667F6 are the original failing scope. Selection 22 inherited-default-remains-nul-and-closes-cleanly and selection 23 inherited-invalid-nomination-refuses-and-closes-cleanly were unstarted. After review and a fresh grant, verify these three ordered originals and join the 20 earlier passing selections and 13 predecessor passes only where their exact inputs and ownership qualify.

2027-01-01 · Cargo stdout 3B626729 reached the original exact-one cleanup assertion with `Ok(Some(2))`. The retained child result D6F4D5AD records `exit=Some(0)` and `job_empty=Ok(Some(2))`. Child stdout CE1F92AA contains `bootstrap=selected role=A` and one passing child test. Child stderr E3B0C442 is empty. The original stopped before selected B and did not record the job membership names.

The focused Windows run must retain each case’s original child PID, complete pre-exit census, exit status and streams, and the final empty-job result with an unchanged lifetime count. The ordered cases must prove selected A and B independently, default NUL, and the intended zero-run refusal. No focused successor has run against A571F5CA.
