	.file	"countbinary.c"
	.text
#APP
	.globl __start       
	__start:             
	li.w $sp, 0x80780000 
	addi.w $sp, $sp, -4  
	st.w $ra, $sp, 0     
	bl main              
	ld.w $ra, $sp, 0     
	addi.w $sp, $sp, 4   
	jr $ra               
	
#NO_APP
	.section	.text,"ax",@progbits
	.align	2
	.align	4
	.globl	main
	.type	main, @function
main:
	lu12i.w	$r12,-2143289344>>12			# 0xffffffff80400000
	ld.w	$r16,$r12,0
	lu12i.w	$r14,-2143289344>>12			# 0xffffffff80400000
	or	$r15,$r0,$r0
	lu12i.w	$r17,-2140143616>>12			# 0xffffffff80700000
	.align	4,54525952,4
.L4:
	ld.w	$r13,$r14,0
	ld.w	$r12,$r14,4
	addi.w	$r14,$r14,8
	xor	$r13,$r16,$r13
	xor	$r12,$r16,$r12
	sltui	$r13,$r13,1
	sltui	$r12,$r12,1
	add.w	$r15,$r15,$r13
	add.w	$r15,$r15,$r12
	bne	$r14,$r17,.L4
	st.w	$r15,$r14,0
	or	$r4,$r0,$r0
	jr	$r1
	.size	main, .-main
	.ident	"GCC: (LoongArch GNU toolchain LA32 v2.0 (20230903)) 8.3.0"
	.section	.note.GNU-stack,"",@progbits
