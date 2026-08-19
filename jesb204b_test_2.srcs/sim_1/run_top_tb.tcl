# Run from the project root with:
#   vivado -mode batch jesb204b_test_2.xpr -source jesb204b_test_2.srcs/sim_1/run_top_tb.tcl

if {[current_project -quiet] eq ""} {
    set project_file [file normalize [file join [pwd] jesb204b_test_2.xpr]]
    open_project $project_file
}
launch_simulation
run all
close_sim
close_project
exit
