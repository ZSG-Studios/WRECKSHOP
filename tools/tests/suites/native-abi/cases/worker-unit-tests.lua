-- Frozen selectors. Discovery or test output must never define its own expectations.
function names()
    return {
        cli = {"a_failed_check_ends_the_worker_with_an_error", "a_live_worker_names_the_cause_of_a_failure",
               "a_measured_worker_runs_inside_the_job"},
        wreckshop_worker = {
            "bindings::live::tests::wire_vectors",
            "bindings::live::tests::split_and_join",
            "bindings::live::tests::invalid_frames",
            "bindings::live::tests::session_order",
            "bindings::live::tests::correlation_and_expiry",
            "bindings::live::tests::movement_session_vectors",
            "bindings::live::tests::movement_session_stream_boundaries",
            "tests::accepts_an_empty_wasm_module",
            "tests::rejects_invalid_or_oversized_input",
            "check::tests::the_command_runs_the_cases_for_a_direct_guest",
            "check::tests::the_command_runs_the_cases_for_a_script_guest",
            "check::tests::the_command_checks_the_managed_counters",
            "check::tests::refuses_an_extra_export",
            "check::tests::direct_guests_cannot_import_host_functions",
            "check::tests::runtime_imports_are_limited_to_the_selected_profile",
            "check::tests::refuses_a_guest_with_other_export_names",
            "check::tests::direct_guests_declare_exactly_one_page",
            "check::tests::rejects_excess_memory_and_incomplete_exchange_buffers",
            "check::tests::separate_stores_do_not_share_memory_or_fuel",
            "check::cases::tests::the_list_holds_every_case_once_and_in_order",
            "check::cases::tests::a_correct_guest_passes_all_86_exchanges",
            "check::cases::tests::records_have_the_exact_little_endian_bytes",
            "check::cases::tests::each_refusal_is_one_word_away_from_an_accepted_request",
            "check::cases::tests::each_refusal_catches_a_gap_that_no_other_case_catches",
            "check::cases::tests::accepted_cases_catch_guests_that_refuse_too_much",
            "check::cases::tests::every_word_of_the_reply_is_compared",
            "check::cases::tests::n1_a_reply_in_request_order_fails",
            "check::cases::tests::n2_a_reply_that_claims_every_action_fails_for_seven_masks",
            "check::cases::tests::n3_a_step_counter_that_stands_still_fails",
            "check::cases::tests::n4_a_guest_that_accepts_everything_fails",
            "check::cases::tests::n5_a_guest_that_declines_everything_fails",
            "check::cases::tests::n6_a_refusal_that_changes_one_byte_ends_the_guest",
            "check::cases::tests::n7_a_wrong_return_length_ends_the_guest",
            "check::cases::tests::n8_a_missing_or_repeated_case_fails_the_count",
            "check::cases::tests::a_refusal_that_moves_private_state_fails_the_next_reply",
            "check::cases::tests::a_fresh_guest_from_the_same_module_replaces_a_faulted_one",
            "check::cases::tests::a1_each_mask_gets_its_own_reply",
            "check::cases::tests::a2_an_input_without_its_grant_is_refused",
            "check::cases::tests::a3_an_unknown_permission_bit_is_refused",
            "check::cases::tests::b1_values_just_outside_a_field_are_refused",
            "check::cases::tests::b2_a_refusal_leaves_every_byte_unchanged",
            "check::cases::tests::b3_the_step_counter_never_wraps",
            "check::cases::tests::b5_a_failed_case_discards_only_its_own_guest",
            "check::cases::tests::b4_the_whole_exchange_buffer_must_fit",
            "check::cases::tests::b6_module_input_stops_one_byte_past_64_mib",
            "check::checkpoint::k1_a_peer_and_a_replacement_continue_after_another_guest_fails",
            "check::checkpoint::k1_control_a_counter_kept_in_the_guest_is_lost_on_rebuild",
            "check::faults::c1_an_epoch_deadline_stops_a_looping_guest",
            "check::faults::c1_control_without_a_deadline_the_loop_ends_on_fuel",
            "check::faults::c1_a_guest_keeps_its_deadline_after_its_runtime_is_dropped",
            "check::faults::c2_zero_fuel_stops_a_warm_call",
            "check::faults::c3_an_expired_deadline_stops_a_call",
            "check::faults::c4_looping_setup_code_is_bounded",
            "check::faults::c5_every_setup_call_has_its_own_fuel",
            "check::faults::c5_a_warm_call_gets_the_gameplay_fuel_only",
            "check::faults::c6_a_looping_load_ends_on_its_own_budget",
            "check::faults::d1_a_direct_guest_declares_exactly_one_page",
            "check::faults::d2_memory_cannot_grow_past_one_page",
            "check::faults::d2_control_growth_succeeds_under_a_two_page_limit",
            "check::faults::d2_luau_memory_grows_to_its_limit_and_no_further",
            "check::faults::d2_csharp_memory_grows_to_its_limit_and_no_further",
            "check::faults::d3_a_direct_guest_imports_nothing",
            "check::faults::d4_exports_and_signatures_must_match_exactly",
            "check::faults::d5_shared_wide_and_second_memories_are_refused",
            "check::faults::d6_tables_are_limited_in_number_and_size",
            "check::faults::d7_interpreter_imports_match_the_profile_and_signature",
            "check::faults::e1_a_trap_drops_only_the_faulted_store",
            "check::faults::e1_control_a_kept_store_carries_on_after_a_trap",
            "check::faults::e2_fuel_and_deadline_faults_drop_only_their_store",
            "check::faults::e3_altered_requests_and_bad_lengths_drop_only_their_store",
            "check::faults::e3_control_a_clean_refusal_keeps_the_guest",
            "check::faults::e4_a_rebuilt_guest_starts_fresh",
            "unwind::guest_stack_overflow_stops_its_guest_and_the_peer_answers",
            "unwind::control_the_stack_limit_decides_where_recursion_stops",
            "unwind::host_panic_is_caught_and_the_peer_answers",
            "unwind::control_an_uncaught_host_panic_ends_its_thread",
            "live::trace::tests::worker_trace_writes_each_exact_row_in_one_call",
            "live::trace::tests::worker_trace_preserves_fault_shape_and_drop_footer",
            "live::trace::tests::worker_trace_bounds_widest_reply_and_refuses_oversized_format",
            "live::trace::tests::worker_trace_short_write_leaves_no_suffix_or_footer",
            "live::trace::tests::worker_trace_preserves_write_error_and_skips_footer",
            "live::tests::a_guest_with_a_wrong_reply_identity_faults_alone",
            "live::tests::the_host_limits_bound_each_exchange",
            "check::measure::tests::load_first_and_later_fuel_are_separate",
            "check::measure::tests::the_largest_module_is_valid_and_fits_the_limit",
        }
    }
end

function check(blocks)
    local expected = names()
    for binary, list in pairs(expected) do
        local seen = {}
        local block = assert(blocks[binary], "Missing ABI binary " .. binary)
        assert(#block.names == #list, "ABI test count differs for " .. binary)
        for _, name in ipairs(block.names) do
            assert(not seen[name], "Repeated ABI test " .. binary .. ": " .. name)
            seen[name] = true
        end
        for _, name in ipairs(list) do
            assert(seen[name], "Missing ABI test " .. binary .. ": " .. name)
        end
    end
    return true
end
