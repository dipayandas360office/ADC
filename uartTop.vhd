
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity top is
    generic (
        baud                : positive := 921600;
        clock_frequency     : positive := 100_000_000
    );
    port (  
        clock                   :   in      std_logic;
        user_reset              :   in      std_logic;  
        control                 :   in      std_logic_vector(3 downto 0); 
        
        ----USB ports-----------------------------
        usb_rs232_rxd           :   in      std_logic;
        usb_rs232_txd           :   out     std_logic;
        
        ----ADC ports-----------------------------
        sclk                    :   out     std_logic;
        cs                      :   out     std_logic;
        sdata                   :   in      std_logic
    );
end top;

architecture rtl of top is
    
    -----Common conrol signals----------------------------------------------------------------------------
    signal command_execute ,checkControl  : std_logic := '0';
    signal command                        : std_logic_vector (7 downto 0);
    signal command_enable                 : std_logic := '0';
    
    
    -----Rx Tx of USB--------------------------------------------------------------------------------------
    signal tx, rx, rx_sync, reset, reset_sync       : std_logic;
    signal fifo_data_in_stb_t , fifo_data_out_stb   : std_logic;
    signal  fifo_data_in_t,fifo_data_out            : std_logic_vector ( 7 downto 0);
    signal fifo_empty, fifo_full_t                  : std_logic;
    signal sendLogic                                : std_logic := '0';
    
    ---ADC signals ------------------------------------------------------------------------------------------
    signal data_ready                                 : std_logic ;
    signal adc_out_data, ADC_data                     : std_logic_vector(15 downto 0);
    signal startConv,readData, newData                : std_logic:= '0';
    signal high                                       : std_logic := '1';
    signal low                                        : std_logic := '0';
    signal timerCount                                 : unsigned(23 downto 0) := "000000000000000000000000";
    signal TimeADC                                    : std_logic_vector(31 downto 0);
    signal DataTypeADC                                : std_logic_vector(7 downto 0);
    signal DeviceID_ADC                               : std_logic_vector(7 downto 0);
    signal TransmitDataADC                            : std_logic_vector(15 downto 0);
    
     ---ADC 2 signals ------------------------------------------------------------------------------------------
    signal data_ready_2                               : std_logic ;
    signal adc_out_data_2, ADC_data_2                 : std_logic_vector(15 downto 0);
    signal startConv_2,readData_2, newData_2          : std_logic:= '0';
    
    ---Transmit control signals -----------------------------------------------------------------------------
    type  Tranmitcontrol is  (ADC_Transmit, Loopback, ADC2_transmit);
    signal DataTranmitActive, ADCreadActive           : std_logic;
    signal DataTime                                   : std_logic_vector(31 downto 0);
    signal DataType                                   : std_logic_vector(7 downto 0);
    signal DeviceID                                   : std_logic_vector(7 downto 0);
    signal TransmitData                               : std_logic_vector(15 downto 0);
    signal byteCount                                  : unsigned(3 downto 0):="0000";
    signal TX_wait_ack ,ack_received                  : std_logic;
    
    ---Timer control signal     -----------------------------------------------------------------------------
    signal TimeCounter                                : unsigned(31 downto 0):= (others=>'0');
    signal ReduceSpeed                                : unsigned(27 downto 0):= (others=>'0');
    signal dataCount                                  : unsigned(15 downto 0):= (others=>'0');
--    signal clk_out1, clk_5MHz, locked                 : std_logic ;
    signal resetTimer                                 : std_logic := '0';
    
    ---State Declaration-------------------------------------------------------------------------------------
    type adc_state is (START_READ, STOP_READ, IDLE);
    
    signal adc_read_state : adc_state := IDLE ;
    
    ---------Clock Wizard liz instantiation--------------------------------------------------------------------
--    component clk_wiz_1
--    port(
--       clk_out1   : out std_logic;
--       clk_out2   : out std_logic;
--       reset      : in  std_logic;
--       locked     : out std_logic;
--       clk_in1    : in std_logic
--        );
--    end component;
  
    -----------adc component declaration----------------------------------------------------------------------
 
    component  adc_read is
        Port (
        clk_in                  : in    std_logic;
        rst                     : in    std_logic;
        sclk                    : out   std_logic;
        startConv               : in    std_logic;
        cs                      : out   std_logic;
        data_ready              : out   std_logic;
        sdata                   : in    std_logic;
        out_data                : out   std_logic_vector (15 downto 0)
        );
        end component;
        
  ------------uart_command component declaration----------------------------------------------------------------    
      
    component UartCommand is
        generic (
            baud                : positive;
            clock_frequency     : positive
        );
        port(  
        clock                   : in   std_logic;
        reset                   : in   std_logic;  
        rx                      : in   std_logic;
        tx                      : out  std_logic;
        fifo_empty              : out  std_logic;
        fifo_full_t             : out  std_logic;
        fifo_data_in_stb_t      : in   std_logic;
        fifo_data_out_stb       : in   std_logic;
        fifo_data_in_t          : in   std_logic_vector(7 downto 0);
        fifo_data_out           : out  std_logic_vector(7 downto 0)
        );
    end component UartCommand;
    
begin
    ----------------------------------------------------------------------------
    --  USB Uart_Command instantiation
    ----------------------------------------------------------------------------
    UartCommandInstance : UartCommand
    generic map (
        baud                => 921600,
        clock_frequency     => clock_frequency
    )
    port map (  
        clock               => clock,
        reset               => reset,    
        rx                  => rx,
        tx                  => tx,
        fifo_empty          => fifo_empty,
        fifo_full_t         => fifo_full_t,
        fifo_data_in_stb_t  =>   fifo_data_in_stb_t,
        fifo_data_out_stb   =>  fifo_data_out_stb,
        fifo_data_in_t      =>  fifo_data_in_t ,   
        fifo_data_out       =>  fifo_data_out
       
    );
    
--    clockInstant : clk_wiz_1
--    port map(
--       clk_out1   => clk_out1,
--       clk_out2   => clk_5MHz,  --- 5 MHz clock
--       reset      => reset,
--       locked     => locked,
--       clk_in1    => clock
--        );
   ----------------------------------------------------------------------------
    -- ADC_read  instantiation
   ----------------------------------------------------------------------------   
    ADC_Read_Instance : adc_read
    
    port map(
        clk_in                => clock,
        rst                   => reset,
        sclk                  => sclk,   
        startConv             => startConv,
        cs                    => cs,
        data_ready            => data_ready, 
        sdata                 => sdata,
        out_data              => adc_out_data     
    );
  
 -----------------------------------------------------------Process Declaration-------------------------------------------------------------------------   
 
    ----------------------------------------------------------------------------
    -- Deglitch inputs
    ----------------------------------------------------------------------------
    deglitch : process (clock)
    begin
        if rising_edge(clock) then
            rx_sync         <= usb_rs232_rxd;
            rx              <= rx_sync;
            reset_sync      <= user_reset;
            reset           <= reset_sync;
            usb_rs232_txd   <= tx;
        end if;
    end process;
    
    
   ----------------------------------------------------------------------------
    -- Rx Tx command controlled
    ----------------------------------------------------------------------------  
 adc_combined_process: process(clock)
    -- Define expanded state type
    type adc_state is (
        IDLE, START_READ, STOP_READ,
        WAIT_ADC_DATA, READ_ADC_DATA, PREPARE_TRANSMIT,
        TRANSMIT_BYTE0, TRANSMIT_BYTE1, TRANSMIT_BYTE2, TRANSMIT_BYTE3,
        TRANSMIT_BYTE4, TRANSMIT_BYTE5, TRANSMIT_BYTE6, TRANSMIT_BYTE7,
        TRANSMIT_BYTE8, TRANSMIT_DONE
    );
   
    variable current_state : adc_state := IDLE;
begin
    if rising_edge(clock) then
        if reset = '1' then
            -- Reset all signals
            current_state := IDLE;
            command_execute <= '0';
            fifo_data_out_stb <= '0';
            startConv <= '0';
            readData <= '0';
            high <= '1';
            low <= '0';
            timerCount <= (others => '0');
            fifo_data_in_stb_t <= '0';
            byteCount <= (others => '0');
            DataTranmitActive <= '0';
            ADCreadActive <= '0';
            TX_wait_ack <= '0';
            sendLogic <= '0';
        else
            -- Default deassertions
            fifo_data_out_stb <= '0';
            fifo_data_in_stb_t <= '0';
            command_execute <= '0';
            if resetTimer = '1' then
                resetTimer <= '0';
            end if;
                            -- Command processing
            if fifo_empty = '0' and sendLogic = '0'  then
                fifo_data_out_stb       <= '1';
                if fifo_data_out = x"31" or fifo_data_out = x"32" then
                    command_execute <= '1';
                    command <= fifo_data_out;
                else    
                    command_execute <= '0';
                    sendLogic <= sendLogic xor '1';
                    if fifo_data_out = x"33" then
                        resetTimer <= '1';
                    end if;
                end if;
            elsif sendLogic = '1' then
                sendLogic <= sendLogic xor '1';
            end if;
           
            
            case current_state is
                when IDLE =>
                    startConv <= '0';
                    readData <= '0';
                    DataTranmitActive <= '0';
                    ADCreadActive <= '0';
                    
                when START_READ =>
                    if timerCount < x"989680" then  -- 10Hz conversion rate
                        timerCount <= timerCount + 1;
                    elsif startConv = '0' then
                        startConv <= '1';
                    end if;
                    
                    if data_ready = '1' and readData = '0' then
                        current_state := READ_ADC_DATA;
                    end if;
                    
                    -- Check for stop command
                    if command_execute = '1' and command = x"32" then
                        current_state := STOP_READ;
                    end if;

                when READ_ADC_DATA =>
                
                    if command_execute = '1' and command = x"32" then
                        current_state := STOP_READ;
                    else
                        ADC_data <= adc_out_data;
                        readData <= '1';
                        dataCount <= dataCount + 1;
                        current_state := PREPARE_TRANSMIT;
                    end if;
                when PREPARE_TRANSMIT =>
                
                    if command_execute = '1' and command = x"32" then
                        current_state := STOP_READ;
                    else
                    TransmitDataADC <= ADC_data;
                    DataTypeADC <= "11111000";
                    DeviceID_ADC <= "00000001";
                    TimeADC <= std_logic_vector(TimeCounter);
                    readData <= '0';
                    startConv <= '0';
                    timerCount <= (others => '0');
                    current_state := TRANSMIT_BYTE0;
                    end if;
                -- Transmission states for each byte
                when TRANSMIT_BYTE0 =>
                    fifo_data_in_stb_t <= '1';
                    fifo_data_in_t <= DataTypeADC;
                    current_state := TRANSMIT_BYTE1;

                when TRANSMIT_BYTE1 =>
                    fifo_data_in_stb_t <= '1';
                    fifo_data_in_t <= std_logic_vector(dataCount(7 downto 0));
                    current_state := TRANSMIT_BYTE2;

                when TRANSMIT_BYTE2 =>
                    fifo_data_in_stb_t <= '1';
                    fifo_data_in_t <= TimeADC(23 downto 16);
                    current_state := TRANSMIT_BYTE3;

                when TRANSMIT_BYTE3 =>
                    fifo_data_in_stb_t <= '1';
                    fifo_data_in_t <= TimeADC(15 downto 8);
                    current_state := TRANSMIT_BYTE4;

                when TRANSMIT_BYTE4 =>
                    fifo_data_in_stb_t <= '1';
                    fifo_data_in_t <= TimeADC(7 downto 0);
                    current_state := TRANSMIT_BYTE5;

                when TRANSMIT_BYTE5 =>
                    fifo_data_in_stb_t <= '1';
                    fifo_data_in_t <= DeviceID_ADC;
                    current_state := TRANSMIT_BYTE6;

                when TRANSMIT_BYTE6 =>
                    fifo_data_in_stb_t <= '1';
                    fifo_data_in_t <= TransmitDataADC(15 downto 8);
                    current_state := TRANSMIT_BYTE7;

                when TRANSMIT_BYTE7 =>
                    fifo_data_in_stb_t <= '1';
                    fifo_data_in_t <= TransmitDataADC(7 downto 0);
                    current_state := TRANSMIT_BYTE8;

                when TRANSMIT_BYTE8 =>
                    fifo_data_in_stb_t <= '1';
                    fifo_data_in_t <= "00001010";  -- LF character
                    TX_wait_ack <= '1';
                    current_state := TRANSMIT_DONE;

                when TRANSMIT_DONE =>
                    fifo_data_in_stb_t <= '0';
                    TX_wait_ack <= '0';
                    current_state := START_READ;  -- Return to start for next conversion

                when STOP_READ =>
                    startConv <= '0';
                    readData <= '0';
                    high <= '1';
                    low <= '0';
                    current_state := IDLE;
                    
                when others =>
                    current_state := IDLE;
            end case;
         end if;
     end if;
end process;   
    ----------------------------TimeStamp  Process---------------------------------------------------------------------------------
    
    timestampProcess : process(clock, resetTimer)
    begin
        if rising_edge(clock) then  
            if reset = '1' or resetTimer = '1' then
--                ReduceSpeed <= (others=>'0');
--                TimeCounter <= (others=>'0');
                ReduceSpeed <= x"0000000";
                TimeCounter <= x"00000000";
            else  
                if ReduceSpeed = x"5F5E100" then  ---to convert 100MHz to 1 Hz
                    TimeCounter <= TimeCounter + 1;
                    ReduceSpeed <= x"0000000";
                else  
                    ReduceSpeed <= ReduceSpeed + 1;
                end if;
            end if;
        end if;
    end process;
   
end rtl;

