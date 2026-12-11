-- Blox Fruits | Shop
-- Add future shop categories by appending another group to ShopGroups.

return function(Context)
    local CommF = Context.CommF

    local UI = Context.UI
    local Create = UI.Create
    local AddCorner = UI.AddCorner
    local AddStroke = UI.AddStroke
    local Colors = UI.Colors
    local Page = UI.ShopPage

    local ShopGroups = {
        {
            Name = "Haki",
            Subtitle = "Purchase combat abilities",
            Items = {
                {
                    Name = "Geppo",
                    Request = function()
                        return CommF:InvokeServer("BuyHaki", "Geppo")
                    end,
                },
                {
                    Name = "Buso",
                    Request = function()
                        return CommF:InvokeServer("BuyHaki", "Buso")
                    end,
                },
                {
                    Name = "Soru",
                    Request = function()
                        return CommF:InvokeServer("BuyHaki", "Soru")
                    end,
                },
            },
        },
    }

    local Scroll = Create("ScrollingFrame", {
        Name = "ShopScroll",
        Position = UDim2.fromOffset(12, 12),
        Size = UDim2.new(1, -24, 1, -24),
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        CanvasSize = UDim2.new(0, 0, 0, 0),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = Colors.Muted,
        Active = true,
    }, Page)

    Create("UIPadding", {
        PaddingRight = UDim.new(0, 6),
        PaddingBottom = UDim.new(0, 6),
    }, Scroll)

    Create("UIListLayout", {
        Padding = UDim.new(0, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
    }, Scroll)

    local HEADER_HEIGHT = 44
    local ROW_HEIGHT = 34
    local ROW_BUTTON_HEIGHT = 30

    local function CreateShopGroup(GroupData, GroupIndex)
        local Items = GroupData.Items or {}
        local ItemsHeight = 8 + (#Items * ROW_HEIGHT)

        local Card = Create("Frame", {
            Name = GroupData.Name .. "Group",
            Size = UDim2.new(1, -6, 0, HEADER_HEIGHT),
            BackgroundColor3 = Colors.Panel,
            BorderSizePixel = 0,
            ClipsDescendants = true,
            LayoutOrder = GroupIndex,
        }, Scroll)
        AddCorner(Card, 6)
        AddStroke(Card, Colors.Border, 0.35)

        local Header = Create("TextButton", {
            Name = "Header",
            Size = UDim2.new(1, 0, 0, HEADER_HEIGHT),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            Text = "",
            AutoButtonColor = false,
        }, Card)

        Create("TextLabel", {
            Position = UDim2.fromOffset(12, 5),
            Size = UDim2.new(1, -58, 0, 18),
            BackgroundTransparency = 1,
            Text = GroupData.Name,
            TextColor3 = Colors.Text,
            TextSize = 12,
            Font = Enum.Font.GothamSemibold,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, Header)

        Create("TextLabel", {
            Position = UDim2.fromOffset(12, 23),
            Size = UDim2.new(1, -58, 0, 14),
            BackgroundTransparency = 1,
            Text = GroupData.Subtitle or (tostring(#Items) .. " items"),
            TextColor3 = Colors.Muted,
            TextSize = 9,
            Font = Enum.Font.Gotham,
            TextXAlignment = Enum.TextXAlignment.Left,
        }, Header)

        local Indicator = Create("TextLabel", {
            Position = UDim2.new(1, -38, 0, 0),
            Size = UDim2.fromOffset(26, HEADER_HEIGHT),
            BackgroundTransparency = 1,
            Text = "+",
            TextColor3 = Colors.Muted,
            TextSize = 16,
            Font = Enum.Font.GothamMedium,
        }, Header)

        local ItemsFrame = Create("Frame", {
            Name = "Items",
            Position = UDim2.fromOffset(0, HEADER_HEIGHT),
            Size = UDim2.new(1, 0, 0, ItemsHeight),
            BackgroundTransparency = 1,
            Visible = false,
        }, Card)

        local Expanded = false
        local function SetExpanded(Value)
            Expanded = Value == true
            ItemsFrame.Visible = Expanded
            Indicator.Text = Expanded and "−" or "+"
            Card.Size = UDim2.new(
                1,
                -6,
                0,
                HEADER_HEIGHT + (Expanded and ItemsHeight or 0)
            )
        end

        Header.MouseButton1Click:Connect(function()
            SetExpanded(not Expanded)
        end)

        for ItemIndex, Item in ipairs(Items) do
            local DefaultText = "Buy " .. Item.Name
            local OptionButton = Create("TextButton", {
                Name = "Buy" .. Item.Name,
                Position = UDim2.fromOffset(8, 4 + ((ItemIndex - 1) * ROW_HEIGHT)),
                Size = UDim2.new(1, -16, 0, ROW_BUTTON_HEIGHT),
                BackgroundColor3 = Colors.PanelHover,
                BorderSizePixel = 0,
                Text = DefaultText,
                TextColor3 = Colors.Text,
                TextSize = 10,
                Font = Enum.Font.GothamSemibold,
                AutoButtonColor = true,
            }, ItemsFrame)
            AddCorner(OptionButton, 5)
            AddStroke(OptionButton, Colors.Border, 0.4)

            local Requesting = false
            OptionButton.MouseButton1Click:Connect(function()
                if Requesting then
                    return
                end

                Requesting = true
                OptionButton.Text = "Sending..."
                OptionButton.AutoButtonColor = false

                task.spawn(function()
                    local Success, RequestError = pcall(Item.Request)
                    if Success then
                        -- This confirms the remote call returned without a local error,
                        -- not that the game server accepted or completed the purchase.
                        OptionButton.Text = "Sent"
                    else
                        OptionButton.Text = "Failed - retry"
                        warn(
                            Context.Brand.Tag .. " Shop request failed for "
                                .. Item.Name
                                .. ": "
                                .. tostring(RequestError)
                        )
                    end

                    task.wait(1.2)
                    if OptionButton.Parent then
                        OptionButton.Text = DefaultText
                        OptionButton.AutoButtonColor = true
                    end
                    Requesting = false
                end)
            end)
        end
    end

    for Index, GroupData in ipairs(ShopGroups) do
        CreateShopGroup(GroupData, Index)
    end
end
